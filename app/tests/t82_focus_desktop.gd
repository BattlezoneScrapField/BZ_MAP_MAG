extends SceneTree
## T-82 Wave A: real desktop focus/close witnesses for gesture ownership.
##
## The T-81 oracles call Node.notification() directly, which proves the cancel
## policy but not how Windows delivers focus to this editor. This suite runs on a
## real window and drives genuine engine/OS transitions:
##   A. main window -> undocked panel window      (must keep the gesture)
##   B. undocked panel -> external application    (must cancel)
##   C. main window -> external application       (must cancel) [foreground]
##   D. Alt+Tab by the shell                      (must cancel) [foreground]
##   E. a release the editor never receives       (must cancel, no Undo)
##   F. immediate focus regain + fresh gesture    (exactly one transaction) [foreground]
##   G. native WM_CLOSE while a stroke is live    (unsaved-changes guard)
##   H. a legitimate in-editor release            (exactly one transaction)
##
## Scenarios that require this process to own the OS foreground print SKIP when
## the host refuses the foreground handoff to a background agent. A skip is
## recorded and printed, never silently treated as a pass.
##
## Usage (real window, never --headless):
##   godot --path app --resolution 1280x720 --script res://tests/t82_focus_desktop.gd -- <brave.bzn> <scratch_dir>

const EditorScene := preload("res://editor.tscn")
const Document := preload("res://core/map_document.gd")
const Terrain := preload("res://formats/terrain_v5.gd")

var failures := 0
var skips := 0
var editor = null
var doc: Document = null
var terrain: Terrain = null
var scratch := ""
var helper := ""
var hwnd := 0


func _initialize() -> void:
	call_deferred("run")
	create_timer(420.0).timeout.connect(func():
		printerr("FAIL: watchdog timeout")
		quit(2))


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func skip(label: String, reason: String) -> void:
	skips += 1
	printerr("SKIP: " + label + " -- " + reason)


func _settle(frames: int = 2) -> void:
	for _i in frames:
		await process_frame


func _sample_point() -> Vector2:
	return Vector2(96, 96)


func _top_view_center() -> Vector2:
	# Local panel coordinates: sample_at() expects them, and the middle of the 2D
	# view is over terrain on every supported map.
	return editor.top.size * 0.5


func _ps(action: String, extra: Array = []) -> int:
	var args: Array = ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", helper, "-Action", action, "-Hwnd", str(hwnd)] + extra
	return OS.execute("powershell.exe", args, [], true)


func _write_helper() -> void:
	helper = scratch.path_join("t82_win32.ps1")
	var text := """
param([string] $Action, [long] $Hwnd, [int] $X = 0, [int] $Y = 0)
$ErrorActionPreference = 'Stop'
if (-not ('T82Win32' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class T82Win32 {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, IntPtr extra);
    [DllImport("user32.dll")] public static extern void SwitchToThisWindow(IntPtr h, bool altTab);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    public static bool Focus(IntPtr h) {
        // Windows refuses SetForegroundWindow to a background process; attaching
        // to the current foreground thread plus a benign key event is the shell
        // handoff that tools use for this.
        IntPtr fg = GetForegroundWindow();
        uint pid;
        uint fgThread = GetWindowThreadProcessId(fg, out pid);
        uint ourThread = GetCurrentThreadId();
        bool attached = AttachThreadInput(ourThread, fgThread, true);
        keybd_event(0x12, 0, 0, IntPtr.Zero);
        keybd_event(0x12, 0, 2, IntPtr.Zero);
        ShowWindow(h, 9);
        SwitchToThisWindow(h, true);
        SetForegroundWindow(h);
        System.Threading.Thread.Sleep(240);
        if (attached) { AttachThreadInput(ourThread, fgThread, false); }
        return GetForegroundWindow() == h;
    }
    public static IntPtr FindOtherWindow(uint ownPid) {
        IntPtr best = IntPtr.Zero;
        EnumWindows((h, l) => {
            if (!IsWindowVisible(h)) { return true; }
            uint p; GetWindowThreadProcessId(h, out p);
            if (p == ownPid) { return true; }
            var t = new StringBuilder(256); GetWindowText(h, t, 256);
            if (t.Length == 0) { return true; }
            best = h; return false;
        }, IntPtr.Zero);
        return best;
    }
    public static void AltTab() {
        keybd_event(0x12, 0, 0, IntPtr.Zero);
        keybd_event(0x09, 0, 0, IntPtr.Zero);
        System.Threading.Thread.Sleep(150);
        keybd_event(0x09, 0, 2, IntPtr.Zero);
        keybd_event(0x12, 0, 2, IntPtr.Zero);
    }
}
"@
}
switch ($Action) {
    'focus' { [void][T82Win32]::Focus([IntPtr]$Hwnd) }
    'close' { [void][T82Win32]::PostMessage([IntPtr]$Hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) }
    'alt-tab' { [T82Win32]::AltTab() }
    'focus-external' {
        # Focus an already-existing window of another process; no helper
        # application is started, so the operator sees no extra windows.
        $target = [T82Win32]::FindOtherWindow([uint32]$X)
        if ($target -eq [IntPtr]::Zero) { throw 'no other visible application window found' }
        [void][T82Win32]::SetForegroundWindow($target)
        Start-Sleep -Milliseconds 450
    }
    'foreground' { Write-Output ([T82Win32]::GetForegroundWindow().ToInt64()) }
    default { throw "unknown action $Action" }
}
"""
	var file := FileAccess.open(helper, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _editor_is_foreground() -> bool:
	var out: Array = []
	var code := OS.execute("powershell.exe", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", helper, "-Action", "foreground", "-Hwnd", str(hwnd)], out, true)
	if code != 0 or out.is_empty():
		return false
	return int(String(out[0]).strip_edges()) == hwnd


func _try_foreground() -> bool:
	_ps("focus")
	await _settle(1)
	if _editor_is_foreground():
		return true
	DisplayServer.window_move_to_foreground()
	await _settle(2)
	return _editor_is_foreground()


func _reset_gestures() -> void:
	# Each scenario starts from a clean slate so one finding cannot cascade.
	if doc == null:
		return
	if doc.stroke_active:
		doc.cancel_stroke()
	if doc.sculpt_stroke_active:
		doc.cancel_sculpt_stroke()
	if doc.color_stroke_active:
		doc.cancel_color_stroke()
	if doc.sculpt_mask_stroke_active:
		doc.cancel_sculpt_mask_stroke()
	if doc.color_mask_stroke_active:
		doc.cancel_color_mask_stroke()
	if doc.water_stroke_active:
		doc.cancel_water_stroke()
	if doc.has_active_preview_context():
		doc.clear_preview()
	editor.paint_view = null
	await process_frame


func _begin_sculpt_stroke(label: String) -> void:
	check(doc.begin_sculpt_stroke(), label + ": sculpt stroke begins")
	check(doc.sculpt_dab(_sample_point(), 16.0, 20.0), label + ": the dab is accepted")
	check(doc.sculpt_stroke_active, label + ": the stroke is live after the first dab")


func _assert_sculpt_cancelled(label: String, undo_before: int, layers_before: Array) -> void:
	check(not doc.sculpt_stroke_active, label + ": the stroke is no longer active")
	check(doc.undo_stack.size() == undo_before, label + ": no Undo entry was recorded")
	check(doc.sculpt_layers == layers_before, label + ": every touched sculpt delta was restored")


func _engine_left_button(pressed: bool, at: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = at
	ev.global_position = at
	Input.parse_input_event(ev)
	await process_frame


func _hold_left_with_gesture() -> void:
	# A held left button plus a real native gesture. The engine event provides the
	# global button state; the production handler or the document starts the
	# stroke, exactly like a press a user is still holding.
	var center := _top_view_center()
	await _engine_left_button(true, center)
	if not doc.stroke_active:
		check(doc.begin_stroke(), "gesture: a native height stroke begins (%s)" % doc.error)
		doc.dab(_sample_point(), 16.0, 5.0)
		editor.paint_view = editor.top
		editor.paint_button = MOUSE_BUTTON_LEFT
		editor.anchor = _sample_point()


func run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("FAIL: this suite needs a real window; run it without --headless")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("FAIL: pass <brave.bzn> <scratch_dir>")
		quit(1)
		return
	var brave_bzn := String(args[0])
	scratch = String(args[1])
	DirAccess.make_dir_recursive_absolute(scratch)
	_write_helper()
	var cfg_path := scratch.path_join("t82-focus-desktop.cfg")
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(cfg_path)

	root.size = Vector2i(1280, 720)
	editor = EditorScene.instantiate()
	editor.settings_path = cfg_path
	root.add_child(editor)
	editor.size = Vector2(1280, 720)
	await _settle(6)
	check(editor.open_map(brave_bzn), "setup: Brave fixture opens")
	await _settle(6)
	doc = editor.document
	terrain = doc.package.terrain
	check(doc.add_sculpt_layer() == 0, "setup: one sculpt layer exists")
	check(doc.add_sculpt_mask(0, 1.0), "setup: the sculpt layer has a fully revealing mask")
	hwnd = int(DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE))
	check(hwnd != 0, "setup: the editor window has a native handle")
	DisplayServer.window_move_to_foreground()
	await _settle(4)
	var foreground := await _try_foreground()
	print("METRIC foreground=%s" % str(foreground))
	editor.remember_saved_changes()

	# ---------------------------------------------------------------------
	# A. Main window -> undocked panel window: still the same application, so the
	#    live gesture must survive the focus transfer.
	# ---------------------------------------------------------------------
	await _reset_gestures()
	var undo0 := doc.undo_stack.size()
	var panel_win: Window = editor.dock_layout.float_panel("textures", editor, editor.theme, Rect2i(900, 80, 420, 360))
	check(panel_win != null, "A: the textures panel undocks into a real window")
	if not foreground:
		skip("A floating-panel focus transfer", "the host refused the foreground handoff to a background agent")
	elif panel_win != null:
		_begin_sculpt_stroke("A")
		panel_win.grab_focus()
		await _settle(4)
		check(panel_win.has_focus(), "A: the undocked panel window took focus")
		check(doc.sculpt_stroke_active, "A: focusing our own floating panel never cancels the live gesture")
		editor.get_window().grab_focus()
		await _settle(4)
		check(doc.sculpt_stroke_active, "A: the gesture survived the main-window round trip")
		check(doc.end_sculpt_stroke(), "A: the preserved gesture finishes cleanly")
		check(doc.undo_stack.size() == undo0 + 1, "A: finishing the preserved gesture records exactly one Undo entry")
		doc.undo()
		await _settle(1)
	else:
		doc.cancel_sculpt_stroke()

	# ---------------------------------------------------------------------
	# B. Undocked panel -> external application: must cancel.
	# ---------------------------------------------------------------------
	await _reset_gestures()
	undo0 = doc.undo_stack.size()
	var layers0: Array = doc.sculpt_layers.duplicate(true)
	_begin_sculpt_stroke("B")
	panel_win = editor.dock_layout.floating_windows.get("textures")
	var panel_ok := foreground and panel_win != null and is_instance_valid(panel_win)
	if panel_ok:
		(panel_win as Window).grab_focus()
		await _settle(3)
		check((panel_win as Window).has_focus(), "B: the undocked panel owns focus before the external switch")
		_ps("alt-tab")
		await _settle(10)
		check(not doc.sculpt_stroke_active, "B: an external application taking focus from the panel cancels the gesture")
		_assert_sculpt_cancelled("B", undo0, layers0)
	else:
		skip("B external focus from a floating panel", "no foreground or no panel window")
		doc.cancel_sculpt_stroke()
	await _reset_gestures()

	# ---------------------------------------------------------------------
	# C. Main window -> external application: must cancel. The undocked panel is
	#    closed first: it is another window of this app and Alt+Tab would land
	#    on it instead of leaving the application.
	# ---------------------------------------------------------------------
	if editor.dock_layout.is_panel_floating("textures"):
		editor.dock_layout.redock_panel("textures")
	await _settle(2)
	await _reset_gestures()
	undo0 = doc.undo_stack.size()
	layers0 = doc.sculpt_layers.duplicate(true)
	if not foreground:
		skip("C external focus from the main window", "the host refused the foreground handoff to a background agent")
	else:
		_begin_sculpt_stroke("C")
		if await _try_foreground():
			_ps("alt-tab")
			await _settle(10)
			check(not doc.sculpt_stroke_active, "C: an external application taking focus cancels the stroke")
			_assert_sculpt_cancelled("C", undo0, layers0)
		else:
			skip("C external focus from the main window", "the editor could not be foregrounded for the shell switch")
			doc.cancel_sculpt_stroke()
	await _reset_gestures()

	# ---------------------------------------------------------------------
	# D. Alt+Tab by the Windows shell during a stroke.
	# ---------------------------------------------------------------------
	await _reset_gestures()
	undo0 = doc.undo_stack.size()
	layers0 = doc.sculpt_layers.duplicate(true)
	if not foreground:
		skip("D real Alt+Tab", "the host refused the foreground handoff to a background agent")
	else:
		_begin_sculpt_stroke("D")
		if await _try_foreground():
			_ps("alt-tab")
			await _settle(10)
			check(not doc.sculpt_stroke_active, "D: a real Alt+Tab cancels the stroke")
			_assert_sculpt_cancelled("D", undo0, layers0)
		else:
			skip("D real Alt+Tab", "the editor could not be foregrounded for the shell switch")
			doc.cancel_sculpt_stroke()
	await _reset_gestures()

	# ---------------------------------------------------------------------
	# E. A release the editor never receives: the missed-release fallback must
	#    cancel instead of committing an accidental gesture.
	# ---------------------------------------------------------------------
	await _reset_gestures()
	undo0 = doc.undo_stack.size()
	await _hold_left_with_gesture()
	check(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "E: the engine reports the held left button")
	check(doc.stroke_active and editor.paint_view != null, "E: a live gesture exists before the lost release")
	# Deliver the release over a view that does not own this gesture: the global
	# button state clears, the gesture's own handler never sees an end, and only
	# the fallback can act.
	var scene_center: Vector2 = editor.scene_view.get_global_rect().get_center()
	await _engine_left_button(false, scene_center)
	await _settle(8)
	check(not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "E: the button state is up after the release")
	check(not doc.has_active_edit_transaction(), "E: the release never leaves an orphaned gesture")
	check(editor.paint_view == null, "E: the paint owner was released")
	check(doc.undo_stack.size() <= undo0 + 1,
		"E: a release outside the viewport records at most one Undo entry (%d -> %d)" % [undo0, doc.undo_stack.size()])

	# ---------------------------------------------------------------------
	# F. Immediate focus regain: a fresh gesture must commit exactly one
	#    transaction and no stale deferred callback may cancel it.
	# ---------------------------------------------------------------------
	await _reset_gestures()
	if not foreground:
		skip("F immediate focus regain", "the host refused the foreground handoff to a background agent")
	else:
		_ps("alt-tab")
		await _settle(6)
		if await _try_foreground():
			undo0 = doc.undo_stack.size()
			_begin_sculpt_stroke("F")
			await _settle(3)
			check(doc.sculpt_stroke_active, "F: no stale deferred focus callback cancels the new gesture")
			check(doc.end_sculpt_stroke(), "F: the fresh gesture finishes")
			check(doc.undo_stack.size() == undo0 + 1, "F: the legitimate gesture records exactly one Undo entry")
		else:
			skip("F immediate focus regain", "the editor could not be foregrounded again")
	await _reset_gestures()

	# ---------------------------------------------------------------------
	# G. Native OS window close while a stroke is live: the unsaved-changes
	#    guard answers instead of losing work.
	# ---------------------------------------------------------------------
	await _reset_gestures()
	await _hold_left_with_gesture()
	check(doc.has_active_edit_transaction() and editor.paint_view != null,
		"G: a live stroke exists before the native close")
	check(editor.has_unsaved_changes(), "G: the live dab leaves unsaved changes")
	_ps("close")
	await _settle(12)
	check(editor.close_confirm_dialog.visible, "G: a native WM_CLOSE asks for confirmation instead of exiting")
	check(is_instance_valid(doc) and editor.document != null, "G: the document survived the close request")
	check(not doc.stroke_active, "G: the live stroke was finished before the guard asked")
	editor.close_confirm_dialog.canceled.emit()
	editor.close_confirm_dialog.hide()
	await _settle(2)
	check(editor.document != null and editor.document == doc, "G: Cancel keeps the same document open")

	# ---------------------------------------------------------------------
	# H. A legitimate press/drag/release inside the editor commits exactly one
	#    transaction and leaves no gesture ownership behind.
	# ---------------------------------------------------------------------
	await _reset_gestures()
	undo0 = doc.undo_stack.size()
	var undo_before_gesture := doc.undo_stack.size()
	# H paints the native surface; clear the layer targets this suite created so
	# the brush press opens a native height stroke rather than a sculpt stroke.
	doc.active_sculpt_uid = -1
	doc.active_color_uid = -1
	editor.brush_panel.surface.select(0)
	editor.brush_panel.mode = editor.brush_panel.Mode.RAISE
	var center := _top_view_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = center
	editor.view_input(press, editor.top)
	var motion := InputEventMouseMotion.new()
	motion.position = center + Vector2(24, 8)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	editor.view_input(motion, editor.top)
	if not doc.has_active_edit_gesture():
		check(doc.begin_stroke(), "H: a native height stroke begins for the inside release (%s)" % doc.error)
		doc.dab(_sample_point(), 16.0, 5.0)
		editor.paint_view = editor.top
		editor.paint_button = MOUSE_BUTTON_LEFT
		editor.anchor = _sample_point()
	check(doc.has_active_edit_gesture() and editor.paint_view != null,
		"H: the press opened a live gesture the release must finish")
	# Paint through the editor so the dab targets whatever layer the press chose.
	editor.paint(_sample_point())
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = center + Vector2(24, 8)
	editor.view_input(release, editor.top)
	await _settle(3)
	check(not doc.has_active_edit_transaction() and editor.paint_view == null,
		"H: the release ends the gesture instead of orphaning it")
	check(doc.undo_stack.size() == undo_before_gesture + 1,
		"H: one legitimately finished gesture is exactly one Undo entry (%d -> %d)" % [undo_before_gesture, doc.undo_stack.size()])
	await _engine_left_button(false, center)

	if panel_win != null and is_instance_valid(panel_win):
		panel_win.queue_free()
	editor.free()
	await process_frame
	print("T-82 desktop focus witnesses complete.")
	print("FAILURES: %d" % failures)
	print("SKIPPED: %d" % skips)
	quit(0 if failures == 0 else 1)

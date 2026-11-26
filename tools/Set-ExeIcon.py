"""Patch a Windows PE executable's main icon (RT_GROUP_ICON / RT_ICON) from a .ico file
using built-in kernel32 BeginUpdateResourceW / UpdateResourceW / EndUpdateResourceW.
Zero external dependencies (no rcedit required)."""
from __future__ import annotations

import ctypes
import struct
import sys
from pathlib import Path

RT_ICON = 3
RT_GROUP_ICON = 14
LANG_NEUTRAL = 0
LANG_EN_US = 1033


def parse_ico(ico_bytes: bytes) -> list[tuple[bytes, bytes]]:
    """Return [(dir_entry_16bytes, image_bytes), ...] from a standard Windows .ico file."""
    if len(ico_bytes) < 6:
        raise ValueError("ICO file too short")
    reserved, res_type, count = struct.unpack_from("<HHH", ico_bytes, 0)
    if reserved != 0 or res_type != 1 or count == 0:
        raise ValueError(f"Invalid ICO header: reserved={reserved}, type={res_type}, count={count}")
    entries: list[tuple[bytes, bytes]] = []
    for i in range(count):
        off = 6 + i * 16
        if off + 16 > len(ico_bytes):
            raise ValueError(f"Truncated ICONDIRENTRY #{i}")
        w, h, color_cnt, res, planes, bpp, img_size, img_off = struct.unpack_from("<BBBBHHII", ico_bytes, off)
        if img_off + img_size > len(ico_bytes) or img_size == 0:
            raise ValueError(f"Invalid image slice for entry #{i}: off={img_off}, size={img_size}")
        if planes == 0:
            planes = 1
        if bpp == 0:
            bpp = 32
        img_data = ico_bytes[img_off : img_off + img_size]
        # GRPICONDIRENTRY is 14 bytes: width, height, colorCount, reserved, planes, bitCount, bytesInRes, nID
        entries.append((struct.pack("<BBBBHHI", w, h, color_cnt, res, planes, bpp, img_size), img_data))
    return entries


def enum_existing_resource_ids(exe_path: Path, res_type: int) -> list[tuple[int | str, int]]:
    """Enumerate existing (name_or_id, lang) pairs for res_type in exe_path."""
    kernel32 = ctypes.windll.kernel32
    kernel32.LoadLibraryExW.argtypes = [ctypes.c_wchar_p, ctypes.c_void_p, ctypes.c_uint32]
    kernel32.LoadLibraryExW.restype = ctypes.c_void_p
    kernel32.FreeLibrary.argtypes = [ctypes.c_void_p]
    kernel32.FreeLibrary.restype = ctypes.c_bool
    ENUMRESNAMEPROC = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)
    ENUMRESLANGPROC = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint16, ctypes.c_void_p)
    kernel32.EnumResourceNamesW.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ENUMRESNAMEPROC, ctypes.c_void_p]
    kernel32.EnumResourceNamesW.restype = ctypes.c_bool
    kernel32.EnumResourceLanguagesW.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ENUMRESLANGPROC, ctypes.c_void_p]
    kernel32.EnumResourceLanguagesW.restype = ctypes.c_bool

    LOAD_LIBRARY_AS_DATAFILE = 0x00000002
    LOAD_LIBRARY_AS_IMAGE_RESOURCE = 0x00000020
    hmod = kernel32.LoadLibraryExW(str(exe_path), None, LOAD_LIBRARY_AS_DATAFILE | LOAD_LIBRARY_AS_IMAGE_RESOURCE)
    if not hmod:
        return []
    found: list[tuple[int | str, int]] = []

    def _on_name(hm, rt, name_ptr, _lparam):
        if name_ptr is None:
            return True
        name_val: int | str
        if name_ptr < 0x10000:
            name_val = int(name_ptr)
        else:
            name_val = ctypes.wstring_at(name_ptr)

        def _on_lang(_hm2, _rt2, _n2, lang, _lp2):
            found.append((name_val, int(lang)))
            return True

        cb_lang = ENUMRESLANGPROC(_on_lang)
        kernel32.EnumResourceLanguagesW(hm, ctypes.c_void_p(res_type), ctypes.c_void_p(name_ptr), cb_lang, 0)
        return True

    cb_name = ENUMRESNAMEPROC(_on_name)
    try:
        kernel32.EnumResourceNamesW(hmod, ctypes.c_void_p(res_type), cb_name, 0)
    finally:
        kernel32.FreeLibrary(hmod)
    return found


def make_int_resource(value: int | str) -> ctypes.c_void_p:
    if isinstance(value, int):
        return ctypes.c_void_p(value)
    return ctypes.cast(ctypes.c_wchar_p(value), ctypes.c_void_p)


def patch_exe_icon(exe_path: Path, ico_path: Path) -> dict[str, object]:
    ico_bytes = ico_path.read_bytes()
    entries = parse_ico(ico_bytes)

    existing_groups = enum_existing_resource_ids(exe_path, RT_GROUP_ICON)
    existing_icons = enum_existing_resource_ids(exe_path, RT_ICON)

    kernel32 = ctypes.windll.kernel32
    kernel32.BeginUpdateResourceW.argtypes = [ctypes.c_wchar_p, ctypes.c_bool]
    kernel32.BeginUpdateResourceW.restype = ctypes.c_void_p
    kernel32.UpdateResourceW.argtypes = [
        ctypes.c_void_p,
        ctypes.c_void_p,
        ctypes.c_void_p,
        ctypes.c_uint16,
        ctypes.c_void_p,
        ctypes.c_uint32,
    ]
    kernel32.UpdateResourceW.restype = ctypes.c_bool
    kernel32.EndUpdateResourceW.argtypes = [ctypes.c_void_p, ctypes.c_bool]
    kernel32.EndUpdateResourceW.restype = ctypes.c_bool

    hupd = kernel32.BeginUpdateResourceW(str(exe_path), False)
    if not hupd:
        raise OSError(f"BeginUpdateResourceW failed for {exe_path} (winerr={ctypes.GetLastError()})")

    committed = False
    try:
        # Remove existing icon resources so Windows Explorer picks our icon cleanly.
        for name_val, lang in existing_groups:
            kernel32.UpdateResourceW(hupd, ctypes.c_void_p(RT_GROUP_ICON), make_int_resource(name_val), lang, None, 0)
        for name_val, lang in existing_icons:
            kernel32.UpdateResourceW(hupd, ctypes.c_void_p(RT_ICON), make_int_resource(name_val), lang, None, 0)

        # Preserve Godot's primary group ID (usually "GODOT_ICON" or 1) if present, else ID 1.
        target_group: int | str = existing_groups[0][0] if existing_groups else 1
        target_lang: int = existing_groups[0][1] if existing_groups else LANG_EN_US

        group_header = bytearray(struct.pack("<HHH", 0, 1, len(entries)))
        for idx, (prefix_12, img_data) in enumerate(entries, start=1):
            buf = ctypes.create_string_buffer(img_data, len(img_data))
            ok = kernel32.UpdateResourceW(
                hupd,
                ctypes.c_void_p(RT_ICON),
                ctypes.c_void_p(idx),
                target_lang,
                ctypes.byref(buf),
                len(img_data),
            )
            if not ok:
                raise OSError(f"UpdateResourceW(RT_ICON, {idx}) failed (winerr={ctypes.GetLastError()})")
            group_header.extend(prefix_12)
            group_header.extend(struct.pack("<H", idx))

        grp_bytes = bytes(group_header)
        grp_buf = ctypes.create_string_buffer(grp_bytes, len(grp_bytes))
        ok_grp = kernel32.UpdateResourceW(
            hupd,
            ctypes.c_void_p(RT_GROUP_ICON),
            make_int_resource(target_group),
            target_lang,
            ctypes.byref(grp_buf),
            len(grp_bytes),
        )
        if not ok_grp:
            raise OSError(f"UpdateResourceW(RT_GROUP_ICON) failed (winerr={ctypes.GetLastError()})")

        if not kernel32.EndUpdateResourceW(hupd, False):
            raise OSError(f"EndUpdateResourceW commit failed (winerr={ctypes.GetLastError()})")
        committed = True
    finally:
        if not committed:
            kernel32.EndUpdateResourceW(hupd, True)

    after_groups = enum_existing_resource_ids(exe_path, RT_GROUP_ICON)
    after_icons = enum_existing_resource_ids(exe_path, RT_ICON)
    return {
        "before_groups": existing_groups,
        "before_icons_count": len(existing_icons),
        "after_groups": after_groups,
        "after_icons_count": len(after_icons),
        "target_group": target_group,
        "target_lang": target_lang,
    }


def main() -> int:
    if len(sys.argv) != 3:
        print("Usage: Set-ExeIcon.py <exe_path> <ico_path>", file=sys.stderr)
        return 2
    res = patch_exe_icon(Path(sys.argv[1]), Path(sys.argv[2]))
    print(res)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

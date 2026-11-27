"""Verify that a Windows PE executable carries exactly the icon images from a .ico.

Reads RT_GROUP_ICON / RT_ICON resources with kernel32 (no external dependencies),
compares every image byte-for-byte with the source ICO, and reports the resource
language. Exit code 0 only when the packaged EXE matches the source icon.
"""
from __future__ import annotations

import ctypes
import hashlib
import importlib.util
import json
import struct
import sys
from pathlib import Path

RT_ICON = 3
RT_GROUP_ICON = 14
LOAD_LIBRARY_AS_DATAFILE = 0x00000002
LOAD_LIBRARY_AS_IMAGE_RESOURCE = 0x00000020


def _load_patcher():
    path = Path(__file__).with_name("Set-ExeIcon.py")
    spec = importlib.util.spec_from_file_location("set_exe_icon", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _resource_bytes(hmod: int, res_type: int, name: bytes, lang: int) -> bytes:
    kernel32 = ctypes.windll.kernel32
    kernel32.FindResourceW.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p]
    kernel32.FindResourceW.restype = ctypes.c_void_p
    kernel32.SizeofResource.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
    kernel32.SizeofResource.restype = ctypes.c_uint32
    kernel32.LoadResource.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
    kernel32.LoadResource.restype = ctypes.c_void_p
    kernel32.LockResource.argtypes = [ctypes.c_void_p]
    kernel32.LockResource.restype = ctypes.c_void_p
    handle = kernel32.FindResourceW(hmod, name, ctypes.c_void_p(res_type))
    if not handle:
        raise OSError(f"FindResourceW failed for type {res_type}")
    size = kernel32.SizeofResource(hmod, handle)
    loaded = kernel32.LoadResource(hmod, handle)
    ptr = kernel32.LockResource(loaded)
    if not ptr or size == 0:
        raise OSError(f"LoadResource failed for type {res_type}")
    return ctypes.string_at(ptr, size)


def verify(exe_path: Path, ico_path: Path) -> dict:
    patcher = _load_patcher()
    ico_bytes = ico_path.read_bytes()
    entries = patcher.parse_ico(ico_bytes)
    kernel32 = ctypes.windll.kernel32
    kernel32.LoadLibraryExW.argtypes = [ctypes.c_wchar_p, ctypes.c_void_p, ctypes.c_uint32]
    kernel32.LoadLibraryExW.restype = ctypes.c_void_p
    kernel32.FreeLibrary.argtypes = [ctypes.c_void_p]
    hmod = kernel32.LoadLibraryExW(
        str(exe_path), None, LOAD_LIBRARY_AS_DATAFILE | LOAD_LIBRARY_AS_IMAGE_RESOURCE
    )
    if not hmod:
        raise OSError("LoadLibraryExW failed")
    try:
        groups = patcher.enum_existing_resource_ids(exe_path, RT_GROUP_ICON)
        icons = patcher.enum_existing_resource_ids(exe_path, RT_ICON)
        if not groups or not icons:
            raise ValueError("EXE has no icon group/icon resources")
        group_id, group_lang = groups[0]
        group_bytes = _resource_bytes(hmod, RT_GROUP_ICON, patcher.make_int_resource(group_id), group_lang)
        reserved, kind, count = struct.unpack_from("<HHH", group_bytes, 0)
        if reserved != 0 or kind != 1 or count != len(entries):
            raise ValueError(f"group header mismatch: reserved={reserved} kind={kind} count={count} want {len(entries)}")
        mismatches = []
        digests = []
        for index in range(count):
            off = 6 + index * 14
            _w, _h, _cc, _r, _planes, _bpp, size, ident = struct.unpack_from("<BBBBHHIH", group_bytes, off)
            image = _resource_bytes(hmod, RT_ICON, ctypes.c_void_p(ident), group_lang)
            expected = entries[index][1]
            if size != len(expected) or image != expected:
                mismatches.append({"index": index + 1, "id": ident, "expected_size": len(expected), "actual_size": len(image)})
            digests.append({"id": ident, "size": len(image), "sha256": hashlib.sha256(image).hexdigest()})
        return {
            "exe": str(exe_path),
            "exe_sha256": hashlib.sha256(exe_path.read_bytes()).hexdigest(),
            "ico": str(ico_path),
            "ico_sha256": hashlib.sha256(ico_bytes).hexdigest(),
            "groups": [{"id": str(g), "lang": l} for g, l in groups],
            "icon_count": len(icons),
            "group_lang": group_lang,
            "entry_count": count,
            "images": digests,
            "mismatches": mismatches,
            "ok": not mismatches,
        }
    finally:
        kernel32.FreeLibrary(ctypes.c_void_p(hmod))


def main() -> int:
    if len(sys.argv) != 3:
        print("Usage: Verify-ExeIcon.py <exe> <ico>", file=sys.stderr)
        return 2
    result = verify(Path(sys.argv[1]), Path(sys.argv[2]))
    print(json.dumps(result, indent=2))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
# Uploads a build to the DST Workshop through the logged-in Steam client, with
# the same calls Don't Starve Mod Tools' uploader makes (creator app 245850).
# Needs Steam running, Don't Starve Mod Tools installed, and DST's
# libsteam_api.so on LD_LIBRARY_PATH (or STEAM_API_LIB pointing at it).
#
#   upload.py create <folder> <preview.png> <title> <description file> <note> <tag>...
#   upload.py update <item id> <folder> <note> <tag>...
#
# create makes a new public item and prints its id; update replaces the files,
# change note and tags of an existing one and leaves title, description and
# preview alone.
import ctypes as C, os, sys, time

DST = 322330
LIB = os.environ.get("STEAM_API_LIB") or os.path.expanduser(
    "~/.local/share/Steam/steamapps/common/Don't Starve Together/bin64/lib64/libsteam_api.so")


class ParamStrings(C.Structure):
    _fields_ = [("strings", C.POINTER(C.c_char_p)), ("num", C.c_int32)]


class CreateResult(C.Structure):  # CreateItemResult_t, callback 3403
    _layout_ = "ms"
    _pack_ = 4
    _fields_ = [("eresult", C.c_int32), ("item", C.c_uint64), ("legal", C.c_bool)]


class SubmitResult(C.Structure):  # SubmitItemUpdateResult_t, callback 3404
    _layout_ = "ms"
    _pack_ = 4
    _fields_ = [("eresult", C.c_int32), ("legal", C.c_bool), ("item", C.c_uint64)]


def fn(s, name, res, args):
    f = getattr(s, name)
    f.restype, f.argtypes = res, args
    return f


def main():
    if len(sys.argv) < 2:
        sys.exit("usage: upload.py create|update ... (see the header of this file)")
    mode, args = sys.argv[1], sys.argv[2:]
    work = os.path.join(os.environ.get("TMPDIR", "/tmp"), "dst-upload")
    os.makedirs(work, exist_ok=True)
    paths = [os.path.abspath(a) for a in args]  # before chdir; only path args are used as paths
    os.chdir(work)
    with open("steam_appid.txt", "w") as f:
        f.write("245850")

    s = C.CDLL(LIB)
    s.SteamAPI_Init.restype = C.c_bool
    if not s.SteamAPI_Init():
        sys.exit("SteamAPI_Init failed (is Steam running and logged in?)")
    s.SteamAPI_SteamUGC_v016.restype = C.c_void_p
    s.SteamAPI_SteamUtils_v010.restype = C.c_void_p
    ugc, utils = s.SteamAPI_SteamUGC_v016(), s.SteamAPI_SteamUtils_v010()
    done = fn(s, "SteamAPI_ISteamUtils_IsAPICallCompleted", C.c_bool, [C.c_void_p, C.c_uint64, C.POINTER(C.c_bool)])
    result = fn(s, "SteamAPI_ISteamUtils_GetAPICallResult", C.c_bool,
                [C.c_void_p, C.c_uint64, C.c_void_p, C.c_int, C.c_int, C.POINTER(C.c_bool)])

    def wait(call, struct, callback):
        failed = C.c_bool()
        deadline = time.time() + 600
        while not done(utils, call, C.byref(failed)):
            if time.time() > deadline:
                sys.exit("timed out")
            s.SteamAPI_RunCallbacks()
            time.sleep(0.2)
        r = struct()
        ok = result(utils, call, C.byref(r), C.sizeof(r), callback, C.byref(failed))
        if not ok or failed.value or r.eresult != 1:
            sys.exit(f"Steam call failed: ok={ok} io_failed={failed.value} eresult={r.eresult}")
        if r.legal:
            print("note: accept the Workshop legal agreement on Steam, or the item stays hidden")
        return r

    if mode == "create":
        folder, preview, title, desc_file, note, tags = paths[0], paths[1], args[2], paths[3], args[4], args[5:]
        with open(desc_file, encoding="utf-8") as f:
            description = f.read()
        create = fn(s, "SteamAPI_ISteamUGC_CreateItem", C.c_uint64, [C.c_void_p, C.c_uint32, C.c_int])
        item = wait(create(ugc, DST, 0), CreateResult, 3403).item  # 0: k_EWorkshopFileTypeCommunity
        print(f"created item {item}")
    elif mode == "update":
        item, folder, note, tags = int(args[0]), paths[1], args[2], args[3:]
    else:
        sys.exit("usage: upload.py create|update ... (see the header of this file)")

    start = fn(s, "SteamAPI_ISteamUGC_StartItemUpdate", C.c_uint64, [C.c_void_p, C.c_uint32, C.c_uint64])
    h = start(ugc, DST, item)
    set_str = lambda name, value: fn(s, name, C.c_bool, [C.c_void_p, C.c_uint64, C.c_char_p])(ugc, h, value.encode())
    assert set_str("SteamAPI_ISteamUGC_SetItemContent", folder), "SetItemContent"
    if mode == "create":
        assert set_str("SteamAPI_ISteamUGC_SetItemTitle", title), "SetItemTitle"
        assert set_str("SteamAPI_ISteamUGC_SetItemDescription", description), "SetItemDescription"
        assert set_str("SteamAPI_ISteamUGC_SetItemPreview", preview), "SetItemPreview"
        vis = fn(s, "SteamAPI_ISteamUGC_SetItemVisibility", C.c_bool, [C.c_void_p, C.c_uint64, C.c_int])
        assert vis(ugc, h, 0), "SetItemVisibility"  # 0: public
    arr = (C.c_char_p * len(tags))(*[t.encode() for t in tags])
    ps = ParamStrings(arr, len(tags))
    set_tags = fn(s, "SteamAPI_ISteamUGC_SetItemTags", C.c_bool, [C.c_void_p, C.c_uint64, C.POINTER(ParamStrings), C.c_bool])
    assert set_tags(ugc, h, C.byref(ps), False), "SetItemTags"
    submit = fn(s, "SteamAPI_ISteamUGC_SubmitItemUpdate", C.c_uint64, [C.c_void_p, C.c_uint64, C.c_char_p])
    wait(submit(ugc, h, note.encode()), SubmitResult, 3404)
    print(f"uploaded item {item}")
    s.SteamAPI_Shutdown()


main()

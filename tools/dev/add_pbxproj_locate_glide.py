# -*- coding: utf-8 -*-
"""把 LocateGlide.swift 登记进 Xcode 工程（手写 pbxproj 需要四处登记）。

照 tools/dev/add_pbxproj_file.py 的写法，锚点换成 ListLocate.swift 那四条。
"""
import io
import re

P = r"ios/JZMusicHelper.xcodeproj/project.pbxproj"
NAME = "LocateGlide.swift"

s = io.open(P, encoding="utf-8", newline="").read()
if NAME in s:
    print("already registered")
    raise SystemExit(0)

ids = set(re.findall(r"[FB][0-9A-F]{23}", s))


def max_id(prefix):
    return max(int(i[1:], 16) for i in ids if i.startswith(prefix))


fid = "F" + format(max_id("F") + 1, "023X")
bid = "B" + format(max_id("B") + 1, "023X")
print("new ids:", fid, bid)
nl = "\r\n" if "\r\n" in s else "\n"

a1 = ("\t\tB00000000000000000000073 /* ListLocate.swift in Sources */ = "
      "{isa = PBXBuildFile; fileRef = F00000000000000000000076 /* ListLocate.swift */; };") + nl
assert a1 in s, "build-file anchor miss"
s = s.replace(a1, a1 + "\t\t" + bid + " /* " + NAME + " in Sources */ = {isa = PBXBuildFile; fileRef = "
              + fid + " /* " + NAME + " */; };" + nl, 1)

a2 = ("\t\tF00000000000000000000076 /* ListLocate.swift */ = {isa = PBXFileReference; "
      "lastKnownFileType = sourcecode.swift; path = ListLocate.swift; sourceTree = \"<group>\"; };") + nl
assert a2 in s, "file-ref anchor miss"
s = s.replace(a2, a2 + "\t\t" + fid + " /* " + NAME + " */ = {isa = PBXFileReference; "
              "lastKnownFileType = sourcecode.swift; path = " + NAME + "; sourceTree = \"<group>\"; };" + nl, 1)

a3 = "\t\t\t\tF00000000000000000000076 /* ListLocate.swift */," + nl
assert a3 in s, "group anchor miss"
s = s.replace(a3, a3 + "\t\t\t\t" + fid + " /* " + NAME + " */," + nl, 1)

a4 = "\t\t\t\tB00000000000000000000073 /* ListLocate.swift in Sources */," + nl
assert a4 in s, "sources anchor miss"
s = s.replace(a4, a4 + "\t\t\t\t" + bid + " /* " + NAME + " in Sources */," + nl, 1)

io.open(P, "w", encoding="utf-8", newline="").write(s)
print("registered")

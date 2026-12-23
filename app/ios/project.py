# Puts our files (platform/xcode/ios/<name>) in the resources of the love-ios target: python3 project.py <love.xcodeproj/project.pbxproj> <name>...
import sys
path, names = sys.argv[1], sys.argv[2:]
text = open(path, encoding="utf-8").read()


def after(anchor, new):
    global text
    if text.count(anchor) != 1:
        sys.exit("project.pbxproj of LÖVE changed, not found once: " + anchor)
    text = text.replace(anchor, anchor + new)


for n, name in enumerate(names, 1):
    FILE, BUILD = f"E3D0000000000000000000F{n}", f"E3D0000000000000000000B{n}"
    after("/* Begin PBXBuildFile section */\n",
          f"\t\t{BUILD} /* {name} in Resources */ = {{isa = PBXBuildFile; fileRef = {FILE} /* {name} */; }};\n")
    after("/* Begin PBXFileReference section */\n",
          f'\t\t{FILE} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = file; name = "{name}"; '
          f'path = "ios/{name}"; sourceTree = SOURCE_ROOT; }};\n')
    after("FA7C636A1A9C49570000FD29 /* Launch Screen.xib in Resources */,\n",
          f"\t\t\t\t{BUILD} /* {name} in Resources */,\n")
open(path, "w", encoding="utf-8").write(text)

# Puts game.love in the resources of the love-ios target: python3 project.py <love.xcodeproj/project.pbxproj>
import sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
FILE, BUILD = "E3D0000000000000000000F1", "E3D0000000000000000000B1"


def after(anchor, new):
    global text
    if text.count(anchor) != 1:
        sys.exit("project.pbxproj of LÖVE changed, not found once: " + anchor)
    text = text.replace(anchor, anchor + new)


after("/* Begin PBXBuildFile section */\n",
      f"\t\t{BUILD} /* game.love in Resources */ = {{isa = PBXBuildFile; fileRef = {FILE} /* game.love */; }};\n")
after("/* Begin PBXFileReference section */\n",
      f"\t\t{FILE} /* game.love */ = {{isa = PBXFileReference; lastKnownFileType = file; name = game.love; "
      'path = ios/game.love; sourceTree = SOURCE_ROOT; };\n')
after("FA7C636A1A9C49570000FD29 /* Launch Screen.xib in Resources */,\n",
      f"\t\t\t\t{BUILD} /* game.love in Resources */,\n")
open(path, "w", encoding="utf-8").write(text)

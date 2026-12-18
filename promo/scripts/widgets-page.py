#!/usr/bin/env python3
"""Moves the app's home screen widgets onto their own page, right after the first one, so scene 7 shows only them.

Usage: widgets-page.py <IconState.plist>. Run with the simulator shut down; SpringBoard reads the file on boot.
"""
import plistlib
import sys
import uuid

APP = "com.mestif.ryadom"
path = sys.argv[1]
with open(path, "rb") as f:
    state = plistlib.load(f)

pages = state["iconLists"]
ids = state["listUniqueIdentifiers"]
ours = lambda item: isinstance(item, dict) and item.get("containerBundleIdentifier") == APP
widgets = [item for page in pages for item in page if ours(item)]
if not widgets:
    sys.exit("no widgets of the app on the home screen; run testPrepareWidgets first")

kept = [[item for item in page if not ours(item)] for page in pages]
pairs = [(page, ident) for page, ident in zip(kept, ids) if page]
# Order on the page as added by testPrepareWidgets: «Покупки» (medium) first, then the two small ones.
widgets.sort(key=lambda item: item.get("gridSize") != "medium")
pairs.insert(1, (widgets, str(uuid.uuid4()).upper()))
state["iconLists"] = [page for page, _ in pairs]
state["listUniqueIdentifiers"] = [ident for _, ident in pairs]
state["listMetadata"] = {k: v for k, v in state.get("listMetadata", {}).items() if k in state["listUniqueIdentifiers"]}

with open(path, "wb") as f:
    plistlib.dump(state, f, fmt=plistlib.FMT_BINARY)
print(f"{len(widgets)} widgets on page 2 of {len(pairs)}")

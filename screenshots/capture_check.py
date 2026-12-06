#!/usr/bin/env python3
"""Exit 0 when a raw capture looks right: not a blank (still loading) screen and a Privacy page that is not
scrolled under the bar. Usage: capture_check.py <png> <name> <kind>"""
import sys
from PIL import Image, ImageStat
path, name, kind = sys.argv[1:4]
im = Image.open(path).convert("L")
w, h = im.size
mid = im.crop((w // 10, h // 5, w * 9 // 10, h * 4 // 5))
if ImageStat.Stat(mid).stddev[0] < 6:
    sys.exit(1)                                          # one flat colour: the app had not drawn yet
if name == "07_privacy" and kind == "iphone":
    # Laid out right, the sky shows under the title; scrolled, a white card sits there.
    if ImageStat.Stat(im.crop((300, 405, 500, 435))).mean[0] > 170:
        sys.exit(1)
    if ImageStat.Stat(im.crop((300, 600, 500, 640))).mean[0] < 190:
        sys.exit(1)                                      # no white card there: the page has not opened yet
if name == "07_privacy" and kind == "ipad":
    if ImageStat.Stat(im.crop((800, 200, 1300, 230))).mean[0] > 170:
        sys.exit(1)                                      # scrolled under the bar
    if ImageStat.Stat(im.crop((800, 300, 1300, 330))).mean[0] < 248:
        sys.exit(1)                                      # the page has not opened yet
sys.exit(0)

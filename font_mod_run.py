#! /usr/bin/env python
# -*- coding: utf-8 -*-

from font_manipulator import *
import glob
import itertools
import os
import sys

start_unicode = "0xE000"
unicode_point_int = int(start_unicode, 0)
pairs = [line.rstrip('\n').split("|") for line in open('font_mod_character_pairs')]
pairs = filter(None, list(itertools.chain.from_iterable(pairs)))

fontname = sys.argv[1]
font_source = sys.argv[2]
font_target = sys.argv[3]
M20 = Schrift(fontname, font_source, font_target)

for pair in pairs:
    name = "uni%X" % unicode_point_int
    M20._ersetzen_durch_Kompositglyph(name, list(pair))
    unicode_point_int = unicode_point_int + 1

for icon in sorted(glob.glob('font_mod_icons/*.txt')):
    rows = [line.rstrip('\n') for line in open(icon, encoding='utf-8') if not line.startswith('#')]
    M20.ersetzen_durch_Pixelbild("uni" + os.path.basename(icon)[:-4], rows)

# Drop the font now, so that its __del__ writes font.props here, because Python 3 doesn't
# promise to run __del__ cleanly at interpreter shutdown.
del M20

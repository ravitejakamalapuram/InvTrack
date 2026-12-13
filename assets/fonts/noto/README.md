# Noto Sans fonts for the family handover PDF

Regular weight of Noto Sans Devanagari, Bengali, Gujarati, Kannada, Malayalam, Tamil and Telugu, taken from Debian's `fonts-noto-core` 20201225-2 and subset with `pyftsubset` to each script's Unicode block (plus ZWNJ, ZWJ and U+25CC), layout features kept, hinting dropped. They are fallback fonts for names and notes in the PDF only; the app UI uses the system fonts.

Licensed under the SIL Open Font License 1.1 (`OFL.txt`, which lists each font's copyright notice from its name table). Noto declares no Reserved Font Name.

To rebuild: `pyftsubset NotoSans<Script>-Regular.ttf --unicodes=<block>,U+200C-200D,U+25CC --layout-features='*' --no-hinting`.

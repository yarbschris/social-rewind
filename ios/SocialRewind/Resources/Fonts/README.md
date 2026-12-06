# Bundled fonts

Both are licensed under the SIL Open Font License 1.1 (license files next to them). Neither
declares a Reserved Font Name, so the modified files below keep their names.

| File | Source | Changes |
|---|---|---|
| `SpaceGrotesk-Bold.ttf` | [space-grotesk](https://github.com/floriankarsten/space-grotesk) `fonts/ttf/static/` | Subset |
| `SpaceGrotesk-SemiBold.ttf` | Same repo, `fonts/ttf/SpaceGrotesk[wght].ttf` | Instanced at wght 600 (fontTools `instancer`), names set, subset |
| `Inter-Regular.ttf`, `Inter-Medium.ttf`, `Inter-SemiBold.ttf` | [Inter v4.1](https://github.com/rsms/inter/releases/tag/v4.1) `extras/ttf/` | Subset |

Subset to Latin (U+0000–024F, U+1E00–1EFF, combining marks), general punctuation, currency,
letterlike symbols, arrows and a few math signs, keeping every OpenType feature. Other scripts fall
back to the system font. `Theme.swift` registers the PostScript names through `UIAppFonts`.

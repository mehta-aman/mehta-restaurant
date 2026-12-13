# Mehta Restaurant typography

The preferred style is small, calm and consistent across the restaurant app. Draw on traditional Rajasthani printed menus through restrained serif headings, warm colours and the existing gold details. Keep the greeting in the dashboard content so the toolbar stays compact.

Use [AppTypography](../../lib/core/app_typography.dart) and the shared Flutter theme in both colour modes. Sizes are logical pixels before accessibility scaling.

| Use | Typeface | Size |
| --- | --- | --- |
| Page heading and greeting | Tiro Devanagari Hindi regular | 22 desktop, 19 compact |
| Section heading | Tiro Devanagari Hindi regular | 17 |
| Form and list content | Hind regular or medium | 13–14 |
| Buttons and actions | Hind semibold | 13 |
| Supporting text | Hind regular | 12 |
| Dashboard totals | Hind | 23 desktop, 19 compact |

Reuse WorkspaceHeader for new screens. Preserve system text scaling, touch areas and legible rupee amounts. Check long names, Hindi text, narrow phones and dark mode before shipping. Receipt layouts are independent.

## Offline assets

The [Hind](https://github.com/google/fonts/tree/main/ofl/hind) and [Tiro Devanagari Hindi](https://github.com/google/fonts/tree/main/ofl/tirodevanagarihindi) fonts and their SIL Open Font Licenses are saved under [assets/fonts](../../assets/fonts). Keep their declarations in pubspec.yaml in sync with the files.

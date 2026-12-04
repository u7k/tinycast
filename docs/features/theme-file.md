# Theme files

A theme file defines a named color palette for the launcher and Settings. Its filename without the extension is the theme ID. To select it from your configuration, see the [appearance settings](settings-file.md#color-themes).

## Install and refresh

Open **Settings → General → Appearance** to choose a palette, even with the settings file switch off.
Under **Default**, select System, Light or Dark. Under **Other**, select a bundled palette and preview its three colors. Installed themes appear under **Custom**.
**Add Custom Theme…** imports a copy into the `themes/` folder beside the channel's settings file.
To keep a theme in dotfiles, put it there or link it into that folder. After editing the installed copy or link target,
choose **Refresh Themes**. The selector and backup store the theme ID.
Copy the theme file separately when moving to a new Mac.

The full filename (including `.json`) and the theme's display name each allow up to 256 characters.
The display name is required. Tinycast reads the folder at launch, after a successful import, and when you
choose **Refresh Themes**. At launch it silently loads all valid themes and skips invalid files.
After an import or manual refresh, a single dialog lists any skipped files and their errors.
Names longer than 256 characters appear as their first 20 characters followed by an ellipsis.

## File format

A version 2 file requires `version`, `name` and `colors` and can be up to 64 KiB.
A named theme has one fixed palette. Its optional `base` sets the native controls and the fallback
for omitted colors (`dark` by default, or `light`). Colors use sRGB hex with optional trailing alpha.
Existing version 1 theme files use their dark palette when present, otherwise their light palette.

```json
{
  "version": 2,
  "name": "Plum",
  "colors": {
    "panelScrim": "#242132D0", "textPrimary": "#F3E8FF", "selection": "#514266"
  }
}
```

Save this example as `plum.json` and import it with **Add Custom Theme…**. If an edit is invalid, correct the reported
field, save again and choose **Refresh Themes**.

## Theme color keys

The `colors` object accepts these 60 optional keys. Use `#RRGGBB` or `#RRGGBBAA` for each value. Write dotted keys literally, for example `"syntax.keyword": "#C792EA"`. Omitted keys use the base appearance. Unknown keys cause validation to fail.

| Where the color is used | Keys in `colors` |
| --- | --- |
| Panel, windows and dialogs | `panelScrim`, `windowSurface`, `dialogDimming`, `tooltipShadow` |
| Text and icons | `textPrimary`, `textSecondary`, `textTertiary`, `menuSymbol`, `iconPlaceholder`, `noteText` |
| Results and menus | `selection`, `rowHover`, `menuHover`, `separator` |
| Controls and cards | `controlSurface`, `controlHover`, `controlPressed`, `border`, `cardFill`, `cardStroke` |
| Compact shortcuts | `compactShortcutSelectionTint`, `compactShortcutSelectedInk` |
| Find and search feedback | `findMatch`, `findCurrent`, `findCurrentInk`, `searchFlash` |
| Emoji grid | `emojiCell`, `emojiHoverBorder`, `emojiSelectionBorder`, `emojiInnerBorder` |
| Window layout previews | `layoutPreviewGround`, `layoutPreviewWindow`, `layoutPreviewWindowSelected` |
| Rooms | `roomPreviewDim`, `roomCardFill`, `roomCardStroke`, `roomCardShadow`, `roomCardDot` |
| Drag and drop | `dropGuide`, `dropGuideArmed`, `dropTarget` |
| Actions and status | `primaryAction`, `destructive`, `success`, `warning`, `progress` |
| Chat composer and terminal | `composerSend`, `composerSendInk`, `terminalSurface` |
| Syntax highlighting | `syntax.keyword`, `syntax.string`, `syntax.number`, `syntax.comment`, `syntax.type`, `syntax.function`, `syntax.constant`, `syntax.attribute`, `syntax.property` |
| Diff highlighting | `syntax.inserted`, `syntax.deleted` |

## Osaka Jade example

This is the [bundled Osaka Jade palette](../../Tinycast/Resources/osaka-jade.json). To customize it, save a copy as `my-jade.json`, change its display name, and import it. Tinycast reserves the built-in theme IDs, including `osaka-jade`.

```json
{
  "version": 2,
  "name": "Osaka Jade",
  "colors": {
    "panelScrim": "#111C18EA",
    "textPrimary": "#C1C497",
    "textSecondary": "#ACD4CF",
    "textTertiary": "#92AF9C",
    "selection": "#32473B",
    "rowHover": "#32473B88",
    "menuHover": "#32473B",
    "controlSurface": "#32473B88",
    "controlHover": "#32473B",
    "border": "#53685B88",
    "separator": "#53685B88",
    "menuSymbol": "#ACD4CF",
    "cardFill": "#32473B88",
    "cardStroke": "#53685B88",
    "primaryAction": "#8CD3CB",
    "dropTarget": "#8CD3CB",
    "progress": "#8CD3CB",
    "destructive": "#FF7569",
    "success": "#63B07A",
    "warning": "#E5C736",
    "noteText": "#C1C497",
    "compactShortcutSelectionTint": "#32473B",
    "compactShortcutSelectedInk": "#C1C497",
    "syntax.keyword": "#D2689C",
    "syntax.string": "#63B07A",
    "syntax.number": "#E5C736",
    "syntax.comment": "#92AF9C",
    "syntax.type": "#E5C736",
    "syntax.function": "#8CD3CB",
    "syntax.constant": "#E5C736",
    "syntax.attribute": "#8CD3CB",
    "syntax.property": "#ACD4CF",
    "syntax.inserted": "#63B07A",
    "syntax.deleted": "#FF7569"
  }
}
```

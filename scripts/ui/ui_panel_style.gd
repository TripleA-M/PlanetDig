extends Object
class_name UiPanelStyle
## Applies DigTokens panel StyleBox (placeholder iron texture) to runtime PanelContainers.


const DigTokensScript = preload("res://resources/ui/dig_tokens.gd")


static func apply_iron_panel(panel: PanelContainer) -> void:
	if panel == null:
		return
	panel.add_theme_stylebox_override("panel", DigTokensScript.make_panel_style(false))

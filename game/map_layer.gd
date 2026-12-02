extends Control
## A thin layer over the map that draws one part of it through a function of the map (given the layer to draw on).
## The hover (outline, ghost building, reach of a gun) is one: the mouse moving to another tile redraws only that layer,
## not the whole map, which is the costly part. The coordinate margins and the minimap are another, so they stay on top of the hover.

var view
var fn: String


func setup(p_view, p_fn: String) -> void:
    view = p_view
    fn = p_fn
    set_anchors_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _draw() -> void:
    if view != null and view.state != null:
        view.call(fn, self)

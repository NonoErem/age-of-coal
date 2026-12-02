extends RefCounted
## The light layers (night lights, fires, searchlight beams) are as big as the game screen so they can sit above the night,
## but they belong to the map: this clips a layer to the map's rectangle so nothing it draws spills onto the interface.
## Call it at the start of the layer's _draw (the clip lasts until the layer is next resized, which always redraws it).


static func clip(layer: Control, map_view: Control) -> void:
    var to_layer: Transform2D = layer.get_global_transform().affine_inverse() * map_view.get_global_transform()
    var rect := Rect2(to_layer * Vector2.ZERO, map_view.size)
    RenderingServer.canvas_item_set_custom_rect(layer.get_canvas_item(), true, rect)
    RenderingServer.canvas_item_set_clip(layer.get_canvas_item(), true)

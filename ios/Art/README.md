# Where the theme pictures come from

Every picture in `App/Resources/Themes` is rendered from a scene built in code with [Blender](https://www.blender.org), so there are no photos to license. They aren't part of the app; this is only for making them again.

```bash
python3.13 -m venv v && v/bin/pip install bpy==5.3.1 numpy pillow
v/bin/python desert.py            # a quick look, in out/
v/bin/python desert.py big        # full size, for dark mode
v/bin/python desert.py big day    # full size, for light mode
v/bin/python grade.py big ../App/Resources/Themes
```

`forest.py` makes the picture for the theme called `fireflies` in the code. What moves (water, snow, lights) is added by the app, in `BackdropScenes.swift`.

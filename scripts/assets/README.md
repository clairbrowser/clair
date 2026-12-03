# Asset scripts

Clair's artwork is drawn as SVG, and the rendered images are committed. Run these by hand after changing a source file, then commit what they write.

| Script                       | Purpose                                                                                                   |
| ---------------------------- | --------------------------------------------------------------------------------------------------------- |
| `render-icon-images.sh`      | Renders the product logo PNGs from their SVG sources, following [`resources/icon/product-logos.txt`](../../resources/icon/product-logos.txt). See [`resources/icon/README.md`](../../resources/icon/README.md). |
| `render-dmg-background.sh`   | Renders the disk image window's background from its SVG into one TIFF with the 1x and 2x images. See [`resources/dmg/README.md`](../../resources/dmg/README.md).      |

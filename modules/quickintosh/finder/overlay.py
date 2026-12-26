"""Keep native toolbar allocation so location banners never overlap controls."""
from pathlib import Path
import sys
import xml.etree.ElementTree as ET


def patch_window(source, destination):
    tree = ET.parse(source)
    matches = tree.findall(".//object[@class='AdwOverlaySplitView']/property[@name='content']/object[@class='AdwToolbarView']")
    if len(matches) != 1:
        raise ValueError('The Nautilus content toolbar template has changed; refusing an ambiguous overlay.')
    toolbar = matches[0]
    # Keep history and view actions in the desktop header at every width.
    root = tree.find(".//template[@class='NautilusWindow']")
    for child in root.findall("child"):
        if child.find("object[@class='AdwBreakpoint']") is not None:
            root.remove(child)
    split = tree.find(".//object[@id='split_view']")
    if split is not None:
        split.find("property[@name='sidebar-width-fraction']").text = "0.26"
        header = split.find("property[@name='sidebar']//object[@class='AdwHeaderBar']")
        title = header.find("property[@name='title-widget']")
        title.clear()
        title.set("name", "title-widget")
        ET.SubElement(title, "object", {"class": "GtkBox"})
        toggle = header.find("child[@type='start']")
        toggle.set("type", "end")
        menu = header.find("child/object[@class='GtkMenuButton']")
        ET.SubElement(ET.SubElement(menu, "style"), "class", name="qi-primary")
        button = toggle.find("object")
        button.set("class", "GtkButton")
        button.find("property[@name='action-name']").text = "win.toggle-sidebar"
        button.find("property[@name='tooltip-text']").text = "Toggle Sidebar"
        button.remove(button.find("property[@name='icon-name']"))
        image = ET.SubElement(ET.SubElement(button, "property", name="child"), "object", {"class": "GtkImage"})
        ET.SubElement(image, "property", name="file").text = str(Path(sys.argv[7]) / "view_sidebar.png") if len(sys.argv)>7 else "view_sidebar.png"
        ET.SubElement(image, "property", name="pixel-size").text = "18"
        ET.SubElement(ET.SubElement(image, "style"), "class", name="qi-picture")
    for name, value in [('extend-content-to-top-edge', 'false'), ('top-bar-style', 'flat')]:
        node = toolbar.find(f"property[@name='{name}']")
        if node is None:
            node = ET.SubElement(toolbar, 'property', name=name)
        node.text = value
    destination = Path(destination)
    destination.parent.mkdir(parents=True, exist_ok=True)
    tree.write(destination, encoding='utf-8', xml_declaration=True)


def patch_history(source, destination):
    tree = ET.parse(source)
    root = tree.find(".//template[@class='NautilusHistoryControls']")
    if root is None:
        raise ValueError('The Nautilus navigation template has changed.')
    ET.SubElement(root, "property", name="valign").text = "center"
    box = root.find("property[@name='child']/object[@class='GtkBox']")
    if box is None:
        raise ValueError('The Nautilus navigation box has changed.')
    spacing = box.find("property[@name='spacing']")
    if spacing is None:
        spacing = ET.SubElement(box, 'property', name='spacing')
    spacing.text = '0'
    for button in box.findall("child/object[@class='GtkButton']"):
        old = button.find("property[@name='icon-name']")
        if old is None:
            continue
        button.remove(old)
        image = ET.SubElement(ET.SubElement(button, "property", name="child"), "object", {"class": "GtkImage"})
        ET.SubElement(image, "property", name="file").text = str(Path(sys.argv[7]) / "history-chevron.png")
        ET.SubElement(image, "property", name="pixel-size").text = "15"
        style = ET.SubElement(image, "style")
        ET.SubElement(style, "class", name="qi-picture")
        if button.get("id") == "forward_button":
            ET.SubElement(style, "class", name="qi-forward")
    alignment = box.find("property[@name='halign']")
    if alignment is None:
        alignment = ET.SubElement(box, 'property', name='halign')
    alignment.text = 'center'
    style = root.find('style')
    if style is None:
        style = ET.SubElement(root, 'style')
    ET.SubElement(style, 'class', name='quickintosh-glass-navigation')
    tree.write(destination, encoding='utf-8', xml_declaration=True)


def patch_toolbar(source, destination):
    tree = ET.parse(source)
    reveal = tree.find(".//object[@id='show_sidebar_button']")
    for binding in reveal.findall("property[@name='visible']"):
        reveal.remove(binding)
    matches = [box for box in tree.findall(".//object[@class='GtkBox']")
               if box.find("child/object[@class='NautilusLocationEntry']") is not None]
    if len(matches) != 1:
        raise ValueError('The Nautilus location entry group has changed.')
    style = matches[0].find('style')
    if style is None:
        style = ET.SubElement(matches[0], 'style')
    ET.SubElement(style, 'class', name='quickintosh-location')
    tree.write(destination, encoding='utf-8', xml_declaration=True)


if __name__ == '__main__':
    patch_window(sys.argv[1], sys.argv[2])
    if len(sys.argv) > 3:
        patch_history(sys.argv[3], sys.argv[4])

    if len(sys.argv) > 5:
        patch_toolbar(sys.argv[5], sys.argv[6])

import argparse
import email.utils
import re
import sys
import time
import xml.etree.ElementTree as ET

SPARKLE = "http://www.andymatuschak.org/xml-namespaces/sparkle"
ET.register_namespace("sparkle", SPARKLE)


def q(tag):
    return f"{{{SPARKLE}}}{tag}"


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--appcast", required=True)
    p.add_argument("--version", required=True)
    p.add_argument("--build", required=True)
    p.add_argument("--url", required=True)
    p.add_argument("--signature", required=True)
    p.add_argument("--minimum-system", default="26.0")
    p.add_argument("--notes", default="https://ntfyd.xyzlab.dev/reference/changelog")
    a = p.parse_args()

    m = re.search(r'sparkle:edSignature="([^"]+)"\s+length="(\d+)"', a.signature)
    if not m:
        sys.exit("signature must be the output of sign_update")
    signature, length = m.groups()

    tree = ET.parse(a.appcast)
    channel = tree.getroot().find("channel")
    for item in channel.findall("item"):
        if item.findtext(q("version")) == a.build:
            sys.exit(f"build {a.build} is already in the appcast")

    item = ET.Element("item")
    ET.SubElement(item, "title").text = f"Version {a.version}"
    ET.SubElement(item, "pubDate").text = email.utils.formatdate(time.time(), usegmt=True)
    ET.SubElement(item, q("version")).text = a.build
    ET.SubElement(item, q("shortVersionString")).text = a.version
    ET.SubElement(item, q("minimumSystemVersion")).text = a.minimum_system
    ET.SubElement(item, q("releaseNotesLink")).text = a.notes
    ET.SubElement(item, "enclosure", {"url": a.url, "length": length, "type": "application/octet-stream", q("edSignature"): signature})

    first = next((i for i, child in enumerate(channel) if child.tag == "item"), len(channel))
    channel.insert(first, item)
    ET.indent(tree, space="  ")
    tree.write(a.appcast, encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    main()

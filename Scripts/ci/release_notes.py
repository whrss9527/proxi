"""CI 和发布时使用同一份双语说明。只要求待发布的一节有翻译。"""
from pathlib import Path
import re
import sys


def render(text, version=None):
    sections = re.split(r"^## ", text, flags=re.MULTILINE)[1:]
    if sections and version is None:
        version = sections[0].partition("（")[0]
    sections = [section for section in sections if section.startswith(f"{version}（")]
    if len(sections) != 1:
        raise ValueError("CHANGELOG.md 中没有唯一的候选版本")
    heading, _, body = sections[0].partition("\n")
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+（[0-9]{4}-[0-9]{2}-[0-9]{2}）", heading):
        raise ValueError("CHANGELOG.md 的版本标题应为 ## 版本号（YYYY-MM-DD）")
    parts = re.split(r"^### (中文|English)$", body, flags=re.MULTILINE)
    if parts[1::2] != ["中文", "English"] or parts[0].strip():
        raise ValueError("版本标题下依次需要 ### 中文 和 ### English")
    zh, en = parts[2].strip(), parts[4].strip()
    if not zh or not en:
        raise ValueError("中英文说明都不能为空")
    return f"""### 中文

{zh}

已用 Developer ID 签名并通过苹果公证，Intel 与 Apple 芯片均通过最终附件安装门禁。

手动安装请下载 Proxi-macos.dmg，打开后把 Proxi 拖到右侧「应用程序」文件夹。ZIP 附件保留用于应用内更新。

### English

{en}

Signed with Developer ID and notarized by Apple. The final downloads passed installation checks on both Intel and Apple silicon Macs.

To install manually, open Proxi-macos.dmg and drag Proxi to the Applications folder on the right. In-app updates use the ZIP files."""


if __name__ == "__main__":
    try:
        print(render(Path("CHANGELOG.md").read_text(encoding="utf-8"), *sys.argv[1:]))
    except ValueError as error:
        sys.exit(str(error))

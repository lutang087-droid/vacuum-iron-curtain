"""Export the four playable nights to linked Chinese reading copies."""
from collections import Counter
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs/narrative"
TITLES = ["第一夜　门禁知道来了几个人", "第二夜　锁门后的客人",
          "第三夜　帘子后面", "第四夜　交件人姓名"]
SCENES = [
    {"pro_1": "序幕 · 镜子", "ivan_open": "伊万 · 淡蓝色的胶",
     "mira_open": "米拉 · 箱底的纸角", "kessler_open": "凯斯勒 · 人数",
     "day_end": "停业与地月联播"},
    {"d02_open1": "开店", "mateo_open": "马特奥 · 磨号稳压阀",
     "mira_d2_open": "米拉 · 空着的手", "cole_open": "科尔 · 二十五块",
     "ivan_d2_open": "伊万 · 船票", "chen_open": "老陈 · 证件核验",
     "kessler_d2_open": "凯斯勒 · 最后一个名额", "robot_open1": "陌生机器人 · 磁条卡",
     "d02_day_end": "打烊与短波"},
    {"d03_open1": "开店", "k3_open": "凯斯勒 · 移交单", "b1_order": "一号卡座",
     "chen3_open": "老陈 · 缺一只阀", "b2_order": "二号卡座",
     "cole3_open": "科尔 · 托盘与蓝皮证", "b3_order": "三号卡座",
     "ivan3_open": "伊万 · 两头碰壁", "b4_order": "四号卡座",
     "bell_open": "贝尔 · 扫描仪", "d03_day_end": "扣款与短波"},
    {"d04_open_branch": "巷口", "morozov_open": "莫罗佐夫 · 昨晚的账",
     "hall_open": "霍尔 · 四枚拾音片的领用单", "zhou_open": "老周 · 谁在用谁的名字",
     "chen4_open": "老陈 · 谁能签字", "cole4_open": "科尔 · 名单和委托",
     "b1_4_order": "一号 · 西区货运", "b2_4_order": "二号 · 东区管网",
     "b3_4_order": "三号 · 极地站", "b4_4_order": "四号 · 联委后勤",
     "d04_day_end": "打烊与短波", "d04_coda": "七段独白", "d04_camp": "关灯"},
]

FLAGS = {
    "empathy": "有察觉情绪能力", "ivan_ok": "伊万第一夜喝到软着陆",
    "ivan_west_rumor": "米拉提过船票", "ivan_warned_glue": "提醒过伊万擦蓝胶",
    "kessler_honest": "报了实际人数", "kessler_tipped_d2": "提醒过凯斯勒有人抢线",
    "mira_box_noticed": "提醒箱子避热，看到交接单", "mira_sold_late": "第三夜才卖消息",
    "cole_admitted_rivalry": "科尔承认在抢线", "item_valve": "手里有稳压阀",
    "chen_tipped_bell": "老陈说过贝尔会敲竹杠", "bell_paid": "付过贝尔钱",
    "in_debt": "昨夜收店时仍欠款", "soviet_monitored": "一局已接入收银机",
    "cole_partner": "是科尔的合伙人", "master_zhou_ok": "老周的酒合口味",
    "mateo_absence_known": "霍尔说过马特奥缺勤", "cole_bugs": "接了委托",
    "kgb_hotline_evidence": "给一局交了物证", "kgb_hotline_called": "向一局口头举报",
    "dia_affiliated": "录音转给霍尔", "d4_night_resolved": "录音交给科尔",
    "cole_flaked_d4": "接了活，没录成也没举报",
}
PAIRS = {
    "temp_bartender_cert": ("没有前任证", "持前任证"),
    "cole_fake_cert": ("没有蓝皮证", "持蓝皮证"),
    "sold_mira_to_cole": ("没卖米拉消息", "卖过米拉消息"),
    "broke_vow": ("没报马特奥", "报过马特奥"),
    "checkpoint_debuff": ("巷口核验已撤", "巷口仍在核验"),
    "cole_cert_offered": ("科尔从未拿出证", "科尔拿出过证"),
}


def read(path):
    return json.loads((ROOT / path).read_text(encoding="utf-8"))


NAMES = {k: v["name"] for k, v in read("data/cast.json").items()}
RECIPES = {v["id"]: v["name"] for v in read("data/drinks.json")["recipes"]}


def condition(key, value):
    if key == "cash":
        return f"至少有 {value} 元"
    for prefix, label in (("affection_", "好感"), ("trust_", "信任")):
        if key.startswith(prefix):
            return f"{NAMES[key[len(prefix):]]}{label}达到 {value}"
    if key in PAIRS:
        return PAIRS[key][value]
    if value is True:
        return FLAGS[key]
    raise ValueError(f"Untranslated condition {key}={value}")


def route_label(row):
    return "，且".join(condition(k, v) for k, v in row.get("requires", {}).items())


def routes(key, node):
    """Each item gives the reader a visible route label and a destination."""
    if "options" in node:
        for option in node["options"]:
            need = route_label(option)
            yield option["text"] + (f"（需满足「{need}」）" if need else ""), option["next"]
    elif "branch" in node:
        for row in node["branch"]:
            label = route_label(row) or "其余情况"
            if key == "zhou_judge_branch" and row["next"] == "zhou_case3":
                label = "两份证都有"
            if key == "d04_coda":
                label = {"cole_bugs": "录到了，自己留着", "": "当面拒绝，也未举报"}.get(
                    next(iter(row.get("requires", {})), ""), label)
            yield label, row["next"]
    elif node.get("mode") == "booth":
        yield "客人满意", node["on_full"]
        yield "勉强收下", node["on_safe"]
        yield ("客人退酒，没贴片" if node.get("allow_bug_plant") else "客人退酒"), node["on_refuse"]
        if "on_refuse_bug_exposed" in node:
            yield "客人退酒，搜走拾音片", node["on_refuse_bug_exposed"]
    elif node.get("type") == "service":
        ok, bad = node["on_ok"]["next"], node["on_bad"]["next"]
        if ok == bad:
            yield "上酒后", ok
        else:
            yield "合口味", ok
            yield "不合口味", bad
    elif "skip_next" in node:
        yield "收听电台", node["next"]
        yield "过载时跳过广播（预留）", node["skip_next"]
    elif "next" in node:
        yield "", node["next"]


def dialogue(node):
    if "text" in node:
        speaker = node["speaker"]
        name = "我 · 独白" if node.get("kind") == "thought" else NAMES.get(speaker, speaker)
        yield f"**{name}**　{node['text']}"
    if "order_text" in node:
        name = node.get("booth_title") or NAMES[node["customer"]]
        yield f"**{name} · 点单**　{node['order_text']}"
        if "accept" in node:
            recipes = "、".join(RECIPES[k] for k in node["accept"])
            if set(node["accept"]) == RECIPES.keys():
                recipes = "任意有效酒谱"
            yield f"合口味的酒　{recipes}"
        if node.get("allow_bug_plant"):
            yield "接了委托，可以只送酒，也可以贴片。客人肯收下酒就能录成。"
    if "options" in node:
        yield "**选择**"
    elif "branch" in node:
        yield "**按经历读，取第一条符合的情况**"


def render(day):
    story = read(f"story/day{day:02}.json")
    nodes = story["nodes"]
    scenes = SCENES[day - 1]
    paths = {k: list(routes(k, v)) for k, v in nodes.items()}
    incoming = Counter(dest for edges in paths.values() for _, dest in edges)
    # Keep uninterrupted exchanges together. Split at both forks and reunions.
    anchors = {story["start"], *scenes}
    anchors.update(dest for dest, count in incoming.items() if count > 1)
    keys = list(nodes)
    for i, key in enumerate(keys):
        if i + 1 < len(keys) and paths[key] != [("", keys[i + 1])]:
            anchors.add(keys[i + 1])
        for label, dest in paths[key]:
            if label or i + 1 == len(keys) or dest != keys[i + 1]:
                anchors.add(dest)
    missing = anchors.difference(keys)
    if missing:
        raise ValueError(f"Missing sections {missing}")
    numbers = {k: f"{i:02}" for i, k in enumerate((k for k in keys if k in anchors), 1)}

    def link(key, title=None):
        return f"[{title or numbers[key]}](#{numbers[key]})"

    parts = [f"# {TITLES[day - 1]} · 逐场剧本",
             "数字是本夜的段号，点数字跳读。没有指路就接着往下读。粗体人名后是剧本原文，条件和跳转是阅读提示。",
             " · ".join(link(k, title) for k, title in scenes.items())]
    for i, (key, node) in enumerate(nodes.items()):
        if key in scenes:
            parts.append("## " + scenes[key])
        if key in anchors:
            parts.append("### " + numbers[key])
        parts.extend(dialogue(node))
        if day == 4 and node.get("type") == "day_end":
            parts.append("**打烊决定**　有录音选交科尔、转霍尔或扣下。没录成可打热线或直接收店。"
                         "详见[四桌与七种收场](branches.md)。")
        edges = paths[key]
        if edges and edges[0][0]:
            parts.append("\n".join(f"- {label} → {link(dest)}" for label, dest in edges))
        elif edges and edges[0][1] in anchors:
            parts.append("接读 " + link(edges[0][1]))
        elif "next_story" in node:
            parts.append(f"下一夜　[{TITLES[day]}](day{day+1:02}.md)")
    parts.append("[回目录](README.md) · [读连续剧情](recap.md) · [看这夜的剧本数据](../../story/day%02d.json)" % day)
    return "\n\n".join(parts) + "\n"


def compile_book(days):
    """Combine the narrative and transcripts. Keep every link local to this file."""
    chapters = ["recap", "cole", "branches", "characters", "world", "threads", "checks"]
    texts = {name: (OUT / f"{name}.md").read_text(encoding="utf-8") for name in chapters}
    texts.update(days)
    titles = ["四夜剧情复盘", "科尔与霍尔", "四桌与七种收场", "其余人物与分支",
              "世界设定与广播", "未解线索", "修订与复核", "第一夜原文", "第二夜原文",
              "第三夜原文", "第四夜原文"]
    sections = dict(zip(texts, titles, strict=True))
    contents = ["# 《真空铁幕》四夜剧情与逐场剧本",
                "一名没有自己名字的酒保，开始替别人保管秘密。\n\n"
                "先读一条实际走过的路线，再看分支。后半部收录四夜对白、选项和点单原文。"
                "各段旁的条件用于查阅，互斥的场景请分开读。试玩止于第四夜。"]
    contents.append("## 目录")
    contents.append(" · ".join(f"[{t}](#{t})" for t in titles[:7]) + "\n\n" +
                    " · ".join(f"[{t}](#{t})" for t in titles[7:]))
    for key, text in texts.items():
        # The last paragraph in each source is navigation for the split edition.
        head, body = text.strip().rsplit("\n\n", 1)[0].split("\n", 1)
        title = sections[key]
        if key in days:
            prefix = title[:3]
            body = re.sub(r"^### (\d+)$", rf"### {prefix}\1", body, flags=re.M)
            body = re.sub(r"\]\(#(\d+)\)", rf"](#{prefix}\1)", body)
        body = re.sub(r"\]\(([a-z0-9]+)\.md\)", lambda m: f"](#{sections[m[1]]})", body)
        body = re.sub(r"^(#+) ", r"#\1 ", body, flags=re.M)
        contents.append("---\n\n## " + title)
        if key != "recap":
            contents.append("**" + head[2:] + "**")
        contents.append(body.strip())
        contents.append("[回到合订本目录](#目录)")
    return "\n\n".join(contents) + "\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Only check for stale copies")
    args = parser.parse_args()
    outputs = {f"day{d:02}": render(d) for d in range(1, len(TITLES) + 1)}
    outputs["full"] = compile_book(outputs)
    for stem, content in outputs.items():
        target = OUT / f"{stem}.md"
        if args.check:
            if not target.exists() or target.read_text(encoding="utf-8") != content:
                raise SystemExit(f"Run python3 tools/story_text.py to refresh {target.name}")
        else:
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(content, encoding="utf-8")
        print(target.name, len(content), "characters")

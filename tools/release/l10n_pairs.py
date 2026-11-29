#!/usr/bin/env python3
"""Every inline `? "中文" : "English"` pair in the app, and — per English
term — the Chinese words it has been given (to find one concept said two ways).

usage: tools/release/l10n_pairs.py [--terms] [--dump]
"""
import re, os, sys, collections, json
ROOTS = ["Hoopwise", "SAMWidgets", "HoopwiseNotifications"]
PAIR = re.compile(r"\?\s*\(?\s*\"((?:[^\"\\]|\\.)*)\"\s*\)?\s*:\s*\(?\s*\"((?:[^\"\\]|\\.)*)\"", re.S)
CJK = re.compile(r"[㐀-鿿]")
pairs = []
for root in ROOTS:
    for d, _, fs in os.walk(root):
        for f in sorted(fs):
            if not f.endswith(".swift"): continue
            p = os.path.join(d, f)
            t = open(p, encoding="utf-8").read()
            for m in PAIR.finditer(t):
                a, b = m.group(1), m.group(2)
                if CJK.search(a) and not CJK.search(b):
                    pairs.append((b, a, p, t.count("\n", 0, m.start()) + 1))
                elif CJK.search(b) and not CJK.search(a):
                    pairs.append((a, b, p, t.count("\n", 0, m.start()) + 1))
if "--dump" in sys.argv:
    json.dump(pairs, open("build/l10n-pairs.json", "w"), ensure_ascii=False, indent=0)
print(len(pairs), "pairs")
# The concepts the glossary fixes, with every Chinese word that could stand for each.
TERMS = {
 "athlete": ["学员", "球员", "运动员", "学生", "队员"],
 "student": ["学员", "球员", "运动员", "学生", "队员"],
 "player": ["学员", "球员", "运动员", "学生", "队员"],
 "session": ["课程", "课时", "训练课", "课堂", "节课", "课", "训练"],
 "class": ["课程", "课时", "训练课", "课堂", "节课", "班级", "班", "课"],
 "program": ["项目", "课程", "班级", "计划", "班", "训练营"],
 "phase": ["阶段", "周期"],
 "drill": ["训练", "练习", "训练项目", "项目"],
 "play": ["战术", "打法"],
 "bundle": ["课包", "课时包", "套餐", "课时"],
 "contract": ["合同", "合约", "协议"],
 "attendance": ["考勤", "出勤", "签到", "点名"],
 "roll call": ["考勤", "出勤", "签到", "点名"],
 "excused": ["请假", "已请假", "事假"],
 "absent": ["缺席", "缺勤", "旷课"],
 "present": ["出席", "到场", "出勤", "到课"],
 "coach": ["教练"],
 "team": ["球队", "队伍", "队"],
 "hub": ["中心", "工具", "资料库"],
 "organization": ["机构", "组织", "俱乐部"],
 "venue": ["场地", "场馆", "地点"],
 "location": ["场地", "场馆", "地点", "位置"],
 "reminder": ["提醒", "备忘"],
 "note": ["笔记", "备注", "记录"],
 "warm-up": ["热身"],
 "skills": ["技术", "技能"],
 "game": ["比赛", "对抗", "游戏"],
 "scrimmage": ["对抗赛", "练习赛", "分组对抗"],
 "plan": ["计划", "教案", "方案"],
 "level": ["水平", "等级", "级别"],
 "evaluation": ["评估", "评价", "测评"],
 "rating": ["评分", "打分", "评级"],
 "rebound": ["篮板"], "assist": ["助攻"], "steal": ["抢断"], "block": ["盖帽", "封盖"],
 "guardian": ["监护人", "家长"], "parent": ["监护人", "家长"],
 "delete": ["删除"], "cancel": ["取消"], "save": ["保存", "存储"], "done": ["完成", "好"],
 "edit": ["编辑", "修改"], "add": ["添加", "新增", "新建", "加入"], "share": ["分享", "共享"],
 "schedule": ["排课", "日程", "安排", "时间表"], "calendar": ["日历"],
 "private": ["私教", "私人", "一对一"], "group": ["团体", "小组", "大课", "班级", "组"],
 "payment": ["付款", "支付", "缴费", "收款"], "revenue": ["收入", "营收"],
 "skipped": ["跳过", "已跳过", "停课"], "completed": ["已完成", "完成", "已结束"],
 "scheduled": ["已排课", "已安排", "已排期", "待上课", "未开始"],
 "focus": ["重点", "专注", "侧重"],
 "library": ["库", "资料库", "训练库"],
 "photo": ["照片", "头像", "相片"],
}
if "--terms" in sys.argv:
    for term, words in TERMS.items():
        c = collections.Counter(); ex = {}
        rx = re.compile(r"(?<![A-Za-z])" + re.escape(term) + r"(?:s|es)?(?![A-Za-z])", re.I)
        for en, zh, p, n in pairs:
            if rx.search(en):
                hit = [w for w in sorted(words, key=len, reverse=True) if w in zh]
                # longest match wins; drop shorter words contained in a matched longer one
                kept = []
                for w in hit:
                    if not any(w in k and w != k for k in kept): kept.append(w)
                key = kept[0] if kept else "(none of the listed)"
                c[key] += 1
                ex.setdefault(key, (en, zh, os.path.basename(p), n))
        print(f"\n{term}: " + ", ".join(f"{k}×{v}" for k, v in c.most_common()))
        for k, v in c.most_common(4):
            en, zh, f, n = ex[k]
            print(f"    {k}: \"{en[:60]}\" → \"{zh[:40]}\"  [{f}:{n}]")

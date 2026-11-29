#!/usr/bin/env python3
"""Glossary check: existing English/Chinese pairs whose Chinese uses a word
the glossary (docs/release/GLOSSARY.md) replaced. Prints file:line, the pair,
and the term to use. Exit 1 when anything is found.

usage: tools/release/l10n_terms.py [path-prefix…]
"""
import re, os, sys, subprocess, json
subprocess.run([sys.executable, os.path.join(os.path.dirname(__file__), "l10n_pairs.py"), "--dump"], capture_output=True)
pairs = json.load(open("build/l10n-pairs.json"))
prefixes = sys.argv[1:]
# (English must match, Chinese must contain one of, use instead, unless Chinese also matches)
RULES = [
 (r"\bprograms?\b", ["训练计划", "新建计划", "本计划", "这个计划", "所有计划", "计划简介", "训练班", "班级", "程序"], "项目", None),
 (r"\borganization\b", ["组织"], "机构", r"组织者|组织进攻|组织数据.*导出"),
 (r"\bpresent\b", ["出席", "出勤"], "到场", None),
 (r"\battend(ed|s|ing)?\b", ["出席"], "到场 / 上课", None),
 (r"\battendance\b", ["考勤"], "出勤 (record) / 点名 (taking it)", None),
 (r"\bathletes?\b|\bstudents?\b", ["运动员", "球员", "学生"], "学员", r"学生证"),
 (r"\bplayers?\b", ["队员"], "球员", None),
 (r"\bbundles?\b", ["套餐", "课包"], "课时包", None),
 (r"\bcontracts?\b", ["合约"], "合同", None),
 (r"\blocations?\b|\bvenues?\b", ["地点", "场馆"], "场地", None),
 (r"\bdrills?\b", ["练习", "训练动作", "训练项目"], "训练", None),
 (r"\blexicon\b", ["术语词典"], "术语", None),
 (r"\bgenerate plan\b", ["自动生成计划"], "生成计划", None),
 (r"\bplan a cycle\b", ["规划训练周期"], "规划周期", None),
 (r"\bshot chart\b", ["热区图"], "投篮热区图", r"投篮热区图"),
 (r"\boptional\b", ["选填"], "可选", None),
 (r"choose from library", ["从图库选择"], "从相册选择", None),
 (r"\bemail\b", ["电子邮箱"], "邮箱", None),
 (r"\bfull name\b", ["全名"], "姓名", None),
 (r"\bcoach notes\b", ["教练备注"], "教练笔记", None),
 (r"\bnew (athlete|drill|play|program|team|session)\b", ["新学员", "新训练", "新战术", "新计划", "创建训练计划"], "新建…", r"新建"),
 (r"\bremove\b", ["移出"], "移除", None),
 (r"\bball handling\b", ["运球"], "控球", None),
 (r"\bskipped\b", ["停课"], "已跳过", None),
 (r"\bscheduled?\b", ["排程", "排期"], "排课 / 已排课", None),
 (r"\bskills\b.*\bwarm-up\b|\bwarm-up\b.*\bskills\b", ["技能"], "技术 (the plan block)", None),
]
n = 0
for en, zh, p, line in pairs:
    if prefixes and not any(p.startswith(x) for x in prefixes): continue
    for rx, bad, good, unless in RULES:
        if re.search(rx, en, re.I) and any(b in zh for b in bad):
            if unless and re.search(unless, zh): continue
            n += 1
            print(f"{p}:{line}: \"{en[:80]}\" → \"{zh[:60]}\"   USE: {good}")
            break
print(f"\n{n} pairs off the glossary")
sys.exit(1 if n else 0)

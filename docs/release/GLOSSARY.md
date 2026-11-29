# Hoopwise glossary — English ↔ 简体中文

One Chinese term per concept. Written 29 November 2026 from the 3,288
English/Chinese pairs already in the app (`tools/release/l10n_pairs.py
--terms` counts them): where the app said one thing two ways, the term in the
"Chinese" column won and the ones under "Not" were replaced. New strings must
use this table.

Where two Chinese words stay, they are two concepts, and the "Use" column
says which is which.

## People

| English | Chinese | Not | Use |
|---|---|---|---|
| Athlete, Student | 学员 | 运动员, 学生, 球员 (for an enrolled child) | A child the coach teaches. Tab, lists, profiles, rosters, contracts. |
| Player | 球员 | 队员 | Someone in a game, on a team, or a number in a play. "Player card" 球员卡. |
| Coach | 教练 | | |
| Parent / Guardian | 家长 / 监护人 | | "Parent/Guardian" 家长/监护人. |
| Private client | 私教学员 | 私教客户 | An athlete with a private contract. |

## Structure

| English | Chinese | Not | Use |
|---|---|---|---|
| Program | 项目 | 训练计划, 计划, 训练班, 班级 | A group with its athletes, schedule and phases. "New Program" 新建项目. |
| Phase | 阶段 | 周期 (for one phase) | "Training phases" 训练阶段. |
| Cycle | 周期 | | Several phases planned to a date. "Plan a Cycle" 规划周期. |
| Session (the event, the tab) | 课程 | 训练课, 课堂 | "New Session" 新建课程. Counted and spoken of as a class: 一节课, 这节课, 下一节课. |
| Class (one session, in a sentence) | 课 / 节课 | 班级, 课堂 | "after class" 课后, "3 classes" 3 节课. A program is a 项目, never a 班级. |
| Roster | 名单 | | 上课名单 is the coach's own spreadsheet and keeps its name. |
| Enrolled / join a program | 加入项目 | 入班 | "Enrollment date" 入学日期 stays. |
| Prepaid session (the unit that is bought and deducted) | 课时 | 课次 | "Deducts 1 session" 扣除 1 课时, "Sessions left" 剩余课时. In a tight count the measure word alone is fine and stays where it is: 剩 7 节. |
| Plan (a session's plan) | 计划 | 教案, 排课 | "Generate Plan" 生成计划. |
| Schedule (verb), Scheduled | 排课, 已排课 | 排程, 排期 | |
| Series (recurring sessions) | 系列 | | "Delete Series" (sessions) 删除整组 stays: it deletes the whole run. |
| Team (one you coach, Hub → Teams) | 球队 | | |
| Team (a side in a class game) | 队伍 | | Create Game only: 添加队伍, 队伍颜色. |
| Organization | 机构 | 组织 | |
| Venue, Location | 场地 | 地点, 场馆 | |
| Hub | 中心 | | Tab name. |
| Home | 首页 | | Tab name. "Home / Away" (a game) 主场 / 客场. |

## Attendance and money

| English | Chinese | Not | Use |
|---|---|---|---|
| Attendance (the record, the rate) | 出勤 | 考勤 | 出勤记录, 出勤率. |
| Roll call (taking it) | 点名 | 签到 | "Take attendance" 点名. "Roll-call photo" 点名照片. |
| Present | 到场 | 出席, 出勤 (as a state) | |
| Excused | 请假 | | |
| Absent | 缺席 | 缺勤, 旷课 | |
| Not marked | 未记录 | 未标记, 未点名 (as a state) | |
| Bundle (prepaid private sessions) | 课时包 | 套餐, 课包 | |
| Contract | 合同 | 合约 | |
| Agreement (the document a parent signs) | 协议 | | 培训协议. Not the same thing as the contract record. |
| Payment | 付款 | 支付, 缴费 | |
| Revenue | 收入 | 营收 | |
| Private (lesson) | 私教 | | "Private lessons" 私教课. |
| Group (lesson) | 团课 | 团体 | |
| Private (kept to this coach) | 私密 | | Privacy, not lesson type. |

## Coaching content

| English | Chinese | Not | Use |
|---|---|---|---|
| Drill | 训练 | 练习, 训练项目, 训练动作 | The library item. "Drills" 训练, "Drill library" 训练库, "Add drills" 添加训练. |
| Play | 战术 | 打法 | |
| Playbook | 战术手册 | | |
| Coach board | 战术板 | | |
| Lexicon | 术语 | 术语词典 | |
| Warm-up | 热身 | | Plan block. |
| Skills (the plan block) | 技术 | | "Warm-up and Skills" 热身和技术. |
| Skill (one of the eight rated abilities) | 技能 | | "Skills Evaluation" 技能评估, 八项技能. |
| Game | 比赛 | | "Small games" (library block) 小游戏 stays. |
| Scrimmage | 对抗赛 | | |
| Evaluation | 评估 | 评价, 测评 | |
| Rating | 评分 | 打分 (as a noun) | |
| Level (in the group) | 水平 | 等级, 级别 | |
| Focus | 重点 | | |
| Notes (a session's, an athlete's) | 笔记 | | 课程笔记, 教练笔记. |
| Note / remark (an optional field on a form) | 备注 | | 备注（可选）. |
| Reminder | 提醒 | | |
| Shot chart | 投篮热区图 | 热区图 | |

The eight skills: 控球 Ball handling · 传球 Passing · 投篮 Shooting · 终结
Finishing · 组织 Playmaking · 球商与视野 Game IQ & vision · 防守 Defense · 脚步与体能
Footwork & athleticism (as in `DrillAttribute`).

## Game statistics

| English | Chinese | Short (live game column) |
|---|---|---|
| Points | 得分 | 分 |
| Rebound | 篮板 | 板 |
| Assist | 助攻 | 助 |
| Steal | 抢断 | 断 |
| Block | 盖帽 | 帽 |
| Field goals (FG) | 投篮 | 投 |

## Buttons and common words

| English | Chinese | Not |
|---|---|---|
| Save | 保存 | 存储 |
| Cancel | 取消 | |
| Done | 完成 | 好, 好的 |
| Delete | 删除 | |
| Remove (take out of a list, the thing stays) | 移除 | 移出 |
| Edit | 编辑 | 修改 |
| Add | 添加 | 新增 |
| New … (create a record) | 新建… | 新…, 创建… |
| Share (send out) | 分享 | |
| Shared (data several people see) | 共享 | |
| Search | 搜索 | |
| Skip | 跳过 | |
| Next / Back | 下一步 / 上一步 | |
| Optional | 可选 | 选填 |
| Photo | 照片 | 相片 |
| Profile photo | 头像 | |
| Choose from Library (photos) | 从相册选择 | 从图库选择 |
| Email | 邮箱 | 邮件 (邮件 is a message), 电子邮箱 |
| Full name | 姓名 | 全名 |
| Completed | 已完成 | |
| Skipped | 已跳过 | |
| Cancelled | 已取消 | |
| Live / In progress | 进行中 | |

## Style

- Simplified Chinese, the way a coach in China would say it to another coach.
  Short. No 您; the app says 你.
- Never 他 / 她 for an athlete: say 该学员, or leave the subject out.
- Chinese sentences take full-width punctuation （，。：；？！“”（））; a label
  with a number keeps the half-width digits with a space each side:
  `剩 7 课时`, `共 12 名学员`.
- Chinese has no plural: `^[\(n) client](inflect: true)` becomes
  `\(n) 位学员`.
- Names of the app's own places are quoted with “ ”: 在“中心”里.
- Product and proper names stay as they are: Hoopwise, iCloud, Claude, PDF,
  FIBA, U10, A3.

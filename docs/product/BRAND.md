# 品牌候选评估

> **状态：D-06 已确认 A「一粒记账 / TallySeed」为首选品牌候选，待进一步核验；暂不更名。** 检索日期 2026-12-20。
>
> 本文件把 **已检索事实**、**未完成的正式检索**、**主观建议** 分开写。品牌与商标都不是法律意见；正式采用前需要做目标市场的商标代理检索与域名确认。本阶段不改 Bundle ID、商品 ID、数据库路径、仓库名、代码、截图或文案里的名称。

## 1. 结论先行

**【已确认 D-06】** 负责人已选定 **A「一粒记账 / TallySeed」为首选候选，待进一步核验，暂不更名**。本文件的初筛支持这个优先级；B 可作为备选，**不建议 C「留白记账 / QuietBook」**（已有同名安卓记账 App、`QuietBook` 关键词被儿童安静书和金融项目占用，且 `.com` / `.app` / `.cn` 都已注册）。

**【未验证】** 三个候选均未完成 CNIPA / USPTO / EUIPO / WIPO 的正式商标检索，也没有向商标代理或律师确认；不能把“App Store 无完全同名”写成“可以用”。A、B 即使暂时没有直接同名，也仍需处理检索、近似判断、注册成本和时间。**不要现在更名；优先候选已定 A，下一步是在负责人授权下完成正式核验。**

## 2. 当前名字的风险（为什么值得重新考虑）

**【现状】** README、工程和 App Store 材料目前仍用「账页 / Ledger」。英文 `Ledger` 在 App Store 搜索中非常拥挤：本次美国区返回 192 条，包含 Ledger Wallet、Ledger - Money, Budget Tracker、Paymnt Ledger、Ledger - Reconcile Your World 等；中国区也出现 Ledger Enterprise、Ledger·口袋账本、Ledger — Who owes you 等。中文「账页」没有检索到完全同名软件，但词义较普通，搜索时容易被其他含“页”的 App 淹没。

**【建议】** 中文名「账页」可保留为工作名，但英文 `Ledger` 不适合作为长期唯一主品牌；若确实在上架前换名，越早越好。现在尚未上架 App Store、也没有用户数据绑定新品牌，工程层面改名成本相对可控；但本阶段仍然「只调研，不更名」。

## 3. 检索范围与限制

本次实际做了以下初筛，**不是商标 clearance**：

- **App Store**：iTunes Search API，2026-12-20，每个查询 10 个店面（`cn, us, gb, hk, tw, jp, de, fr, ca, au`），`entity=software`，`limit=200` 查询；比较 `trackName` 的 trim + 小写完全匹配。也会看前几条相似命中和相关类别。
- **GitHub**：GitHub REST repository search（`in:name` / `in:description`；中文完整词用引号查 `in:name,description`），记录仓库名、star、描述。只查仓库，不查代码或包注册表。
- **Domain**：对 `.com` 用 Verisign RDAP，对 `.app` 用 Google Registry RDAP，对 `.cn` 用本机 `whois` 查询，均为 2026-12-20。未查 `.io` / `.ai` / `.net` / `.co` 等，也未查询社交媒体账号的完整占用。
- **公开网页**：对候选名与“app / 记账 / 商标”等词做了公开搜索，用于发现明显同名产品或页面；没有做正式商标数据库、公司注册信息或 App 商店 Android 全量检索。
- **未完成**：CNIPA、USPTO、EUIPO、WIPO 的正式商标检索；Android Google Play / 国内应用商店的全量检索；域名是否可注册的付款确认；商标可注册性 / 近似判断；任何法律意见。

App Store 没有完全同名只说明**这次查询时点、这些地区、这个搜索索引**没有返回完全相等的 `trackName`；索引有延迟、同音、近似拼写、图标 / 含义近似也仍可能冲突。

## 4. A：一粒记账 / TallySeed（优先研究对象）

### 4.1 已检索事实

- **App Store**：6 个候选名的完全同名查询在 10 个店面均为 0。`TallySeed` 在美国 / 英国 / 加拿大 / 澳大利亚的搜索结果主要是 `Tally Counter`、`Count On Me: Tally Counter` 等计数器，没有看到同名记账 App。`一粒记账` 在 10 个店面也未出现完全同名条目。
- **相近词占用**：App Store 有一个名为「一粒」的 Productivity 类 App（开发者 力 王，`id6760984298`，美国 / 英国 / 香港 / 日本 / 加拿大 / 澳大利亚等可见），以及「一粒云」（`id1075694482`）。它们不是记账 App，但说明“用一个更短的「一粒」搜产品”时会有竞争。中国区搜索「一粒」还有「一粒云」「一念逍遥」等结果。来源：[一粒 App Store](https://apps.apple.com/us/app/id6760984298)、[一粒云](https://apps.apple.com/us/app/id1075694482)。
- **GitHub**：`tallyseed in:name` = 0；`tallyseed in:description` = 0；带空格的 `tally seed in:name` 有 2 个非商业小仓库（0 star），例如 `LunarChickadee/SeedTallyMultiOrderCode`。`@tallyseed` GitHub 用户查询返回 404（不代表今后不会注册）。按“只有仓库名 / 描述搜索”的口径，无明显同名产品仓库。
- **域名（当日）**：`tallyseed.com` 在 Verisign RDAP 无记录；`tallyseed.app` 在 Google Registry RDAP 无记录；`tallyseed.cn` whois 返回 `No matching record.`。**这表示查询时点未查询到注册记录，不构成保留，也不构成商标安全。**
- **公开网页**：未发现明确以 TallySeed 命名的记账 App 页面；搜索「TallySeed app」「TallySeed accounting」未返回可靠的同名软件结果。存在 `Tally` 家族的计数 / 财务产品（例如 TallyPrime、TallyMint）及通用“tally”词，详见主观评估。
- **正式商标**：未检索；结果为空不代表可注册。

### 4.2 主观评估（建议，不是事实）

- **语义**：中文“一粒”是谷物 / 种子单位，有“从小处开始、积少成多”的记账叙事；英文 `Tally` 有“计数、核对账目”的直接含义，`Seed` 有种子 / 起点感。结合自然。
- **发音与记忆**：TallySeed = /ˈtæli siːd/，两个常见英文词，读法和拼写直观；中文“yī lì jì zhàng”顺口。国际用户可能不马上知道“Tally”是会计旧词，但至少比不认识的造词好记。
- **视觉与扩展**：可以做出“一粒种子 / 谷粒 + 计数刻度 / 账本页”的简洁标记；“一粒”能包容不同功能扩展，不一定局限为“账本”。建议不要画成幼态豆子或直接复制现有种子 / 记账图标。
- **风险**：`Tally` 在计数器和财务软件里出现频繁，商标近似审查中可能被要求区分；`一粒` 也是日常词、已有同名 Productivity App。**优先用完整名称「一粒记账」和 `TallySeed`，不要单独用「一粒」当跨语言品牌。**

## 5. B：小栗记账 / TallyNut（第二备选）

### 5.1 已检索事实

- **App Store**：10 个店面无完全同名；`TallyNut` 的搜索结果多为坚果食品、Tally Counter 或其他无关 App。`小栗记账` 无完全同名，但存在音近 / 形近的「小狸记账」（`id` 可见于 US 等地区搜索）和「小栗子键盘」；「小栗」搜索结果多是文玩 / 核桃 / 游戏等，而不是财务。
- **GitHub**：`tallynut in:name` = 0；`tallynut in:description` = 0；`@tallynut` 用户不存在（404）。
- **域名**：`tallynut.com` 已注册（RDAP：创建 2025-11-18，到期 2027-11-18，注册商保护锁）；`tallynut.app` 当日无 RDAP 记录；`tallynut.cn` whois 无匹配记录。`.com` 已注册会带来收购或换域名的额外成本。
- **正式商标**：未检索，不可据此判断可用。

### 5.2 主观评估

- **语义**：“小栗”可爱、亲和，容易联想到栗子；“栗”也与“一粒 / 粒”同音，和记账颗粒有双关。`TallyNut` 把 Tally 和 Nut 拼在一起，对国际用户略显随意。
- **风险**：英文 `nut` 有“坚果”“狂热者 / 怪人”等俚语含义，作为财务工具名称可能被读成“计数狂 / 坚果记账”，严肃感弱；`.com` 已被注册；“小栗”容易与食品、文具、IP 形象混淆。Tally 固有商标近似问题仍存在。
- **建议**：只作为备选。若负责人偏好可爱风格，需先验证目标市场含义与商标。

## 6. C：留白记账 / QuietBook（不建议优先）

### 6.1 已检索事实

- **App Store**：`留白记账` / `QuietBook` 完全同名在 10 个店面均为 0；`留白` 的搜索结果包含多个不同品类 App：`留白 - 給照片添加白邊框`（`id1232787087`）、`Liubai - Private Notes`（`id6758817898`）、`留白 | WHITE` 和 `留白 Still`；`Quietbooks` 是 Book 类 App（`id6828554702`）。英文检索还把 `QuietBook` 与安静书 / 白噪音 / 阅读类产品联系起来。
- **已有同名中文 App 的证据**：第三方下载站 `25pp.com` 和 `ali213.net` 有「留白记账」App 页面（分别显示极简记账介绍、2022 年版本和 Android 下载），另有 2026 年下载站条目。**足以判定品牌冲突需要高度警惕；但未核实这些页面是否仍有效、是否官方、是否为同一发行者。**
- **GitHub**：`quietbook in:name` 14 个仓库，包括金融相关的 `karagozemin/QuietBook`（保密 bookbuilding，2 star）、儿童安静书 `gearley85/QuietBook`、其他个人仓库、`Quietbooks` 金融项目仓库；`quietbook in:description` 还命中 QuietBook。`@quietbook` GitHub 用户存在。中文完整词 `留白记账` 的引号查询为 0，但一般化搜索会返回大量同名词。
- **站点**：存在 `devpost.com/software/quietbooks` 的本地金融数据工具项目。来源：[QuietBooks](https://devpost.com/software/quietbooks)。
- **域名**：`quietbook.com` 自 2003 年注册；`quietbook.app` 已注册；`quietbook.cn` 注册于 2026-03-11、到期 2027-03-11。三处均需交易或已不可用。
- **正式商标**：未检索；但从已有命名拥挤度看风险高于 A / B。

### 6.2 主观评估

- **语义**：“留白”克制、东方、有呼吸感，和本地优先的安静气质很搭；`QuietBook` 对英文使用者却容易与幼儿“安静书 / 布书”混淆，也容易与“quiet book”普通词组合。作为金融 App 的独特性弱。
- **风险**：已有中文同名 App 下载页面、英文同名产品 / 项目、关键词拥挤、域名全部已注册。**建议停止把它作为主要候选**，除非负责人愿意为更名或收购付出品牌清理成本并先做法律检索。

## 7. 对比与建议

| 候选 | App Store 完全同名（本次） | 相近 / 拥挤程度 | GitHub 同名仓库初筛 | 关键域名 | 正式商标 | 审计建议 |
| --- | --- | --- | --- | --- | --- | --- |
| **A 一粒记账 / TallySeed** | 0 | 低到中；Tally 通用词及“一粒”短名有竞争 | 无明确同名 | .com/.app/.cn 查询时点未见记录 | 未检索 | **D-06 首选；待正式核验，暂不更名** |
| B 小栗记账 / TallyNut | 0 | 中；“小栗 / 小狸”与食品 / 键盘类相近 | 无 | .com 已注册；.app/.cn 未查到记录 | 未检索 | 备选；需评估语义与域名成本 |
| C 留白记账 / QuietBook | 0 | 高；有同名中文下载页与大量 QuietBook 项目 | 14 个 name 命中 | .com/.app/.cn 均已注册 | 未检索 | **不建议继续作为主候选** |

**D-06 后的下一步（仍不更名，独立于研发）**：

1. 在负责人授权下，对 A 做 CNIPA、USPTO、EUIPO / WIPO 的正式检索（第 9 类与第 42 类优先，是否加第 35/36 类由代理确认）；同时确认 App Store Connect 名称预留和 App Store 同名 / 近似情况。
2. 在**未获得检索结论前**，不更名工程与商品 ID。可尝试登记 `tallyseed.com` / `.app` / `.cn`；域名可注册不等于商标可用，仍以正式检索为准。
3. 若 A 检索不通过，再用 B；C 仅在负责人愿意接受较高冲突与品牌清理成本时重新评估。若三者都不能用，再开一轮新候选。
4. 品牌核验是独立工作流，**不作为 P2–P4 的研发前置**；是否更名与更名时点由负责人另行批准。

## 8. 明确未验证

- 无正式商标数据库结果；无官方或律师确认的风险等级。
- Android 及应用商店、社交媒体、公司注册的完整同名检索未做。
- `.cn` whois 受注册局与网络影响；`.com` / `.app` RDAP 只能证明当日查询无记录。
- App Store 搜索索引可能延迟；App Store Connect 名称是否可用只能在账号中最终验证。
- 本文件不构成商标、域名或商业建议；数字与日期均以本次 2026-12-20 检索为限。

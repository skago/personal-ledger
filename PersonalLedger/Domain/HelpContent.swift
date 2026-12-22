import Foundation

struct HelpTopic: Identifiable, Hashable {
    let id: String
    let icon: String
    let title: String
    let body: String
}

enum HelpContent {
    static let faq: [HelpTopic] = [
        HelpTopic(
            id: "first-entry", icon: "plus.circle.fill",
            title: "怎样记第一笔账？",
            body: "打开底部「记一笔」，选择支出或收入，输入金额，选择分类后保存。可在「明细」点按账单查看详情并修改或删除。已有历史数据时，可在「我的 → 数据管理 → 导入 CSV 账单」导入。"
        ),
        HelpTopic(
            id: "categories-tags", icon: "square.grid.2x2.fill",
            title: "分类、二级分类和标签有什么区别？",
            body: "分类用于收支统计，最多两级；有子分类的一级分类不能直接用于账单，请选到具体二级分类。标签可跨分类标记场景，不参与分类统计；常用商户是可复用的商户/对象快捷项。它们都可在「我的」里管理。系统「待分类」用于未填写分类的记录。"
        ),
        HelpTopic(
            id: "currencies", icon: "banknote.fill",
            title: "多币种与汇率怎么计算？",
            body: "每笔账单保留原始币种与金额；在「我的 → 货币与汇率」可设置基准货币和手动汇率。统计按已保存的换算快照汇总，不会用当前汇率重算历史。没有汇率的记录标为「未换算」，不计入基准币种总额。"
        ),
        HelpTopic(
            id: "monthly-review", icon: "book.closed.fill",
            title: "月度回顾怎样统计？",
            body: "月度回顾按本机已保存的基准货币快照汇总，已换算的收入与支出进入合计；没有汇率的未换算账单单列，不计入合计。完整自然月才会与上个月比较，当前月只显示截至今天的累计。持续变化要求该分类连续四个完整自然月都有账单且逐月严格上升或下降，缺月不会补零。相关账单只列出与报告相同的已换算支出，并与报告使用同一期间。"
        ),
        HelpTopic(
            id: "app-lock", icon: "lock.shield.fill",
            title: "应用锁能保护什么？",
            body: "应用锁在打开 App 或从后台返回时要求 Face ID、Touch ID 或 iPhone 密码，减少他人直接查看本机界面的机会。它不加密数据库，也不保护你导出的 JSON、CSV 或 .plbackup 文件；请把独立备份保存到你信任的位置。"
        )
    ]

    static let backup: [HelpTopic] = [
        HelpTopic(
            id: "backup-types", icon: "externaldrive.fill",
            title: "完整备份、安全副本和 CSV 有什么区别？",
            body: "完整 JSON / .plbackup 备份可用于完整恢复账本；安全副本是 App 在恢复或导入前自动创建的本地完整恢复点，只保存在 App 沙盒内，删除 App 可能一并删除；CSV 适合查看、整理和交换账单，但不包含设置、分类图标等完整状态，不能代替完整备份。"
        ),
        HelpTopic(
            id: "restore-device", icon: "arrow.triangle.2.circlepath",
            title: "怎样恢复备份或换到新设备？",
            body: "在「我的 → 数据管理 → 从备份恢复」选择完整 JSON 或 .plbackup。App 会先校验文件，恢复前为当前账本生成安全副本，再在临时库构建并校验后替换当前账本。换设备时，请先把独立备份文件通过你信任的方式传到新设备；账页没有账号云同步。"
        ),
        HelpTopic(
            id: "auto-backup", icon: "clock.arrow.circlepath",
            title: "自动备份写到哪里？是云同步吗？",
            body: "自动备份需要你主动开启并选择本机或文件提供商中的文件夹，按设定条件触发，并按你选择的 5、10 或 20 份保留。它生成完整快照文件，不是账号登录、实时同步或冲突合并。若保存到 iCloud Drive 等文件夹，该文件夹的文件同步由系统或服务提供商处理。"
        ),
        HelpTopic(
            id: "backup-reminder", icon: "bell.badge.fill",
            title: "备份提醒怎样判定？",
            body: "仅当你确实有一个保存到其他位置的独立完整备份后，才算已完成备份。安全副本、CSV、范围备份和仅保存在 App 沙盒里的本机自动快照都不算；写入所选文件夹也不代表已验证云同步成功。提醒只在数据管理页内出现，不会遮挡记账或保存。"
        ),
        HelpTopic(
            id: "safety-copy", icon: "shield.checkered",
            title: "恢复前安全副本有什么用？",
            body: "每次恢复或导入前，账页都会先生成当前账本的完整安全副本。若结果不符合预期，可在「我的 → 数据管理 → 安全副本」查看并恢复。安全副本只保存在本机沙盒，删除 App 可能一并删除，不能替代独立备份。"
        )
    ]

    static let importExport: [HelpTopic] = [
        HelpTopic(
            id: "csv-import", icon: "square.and.arrow.down.fill",
            title: "怎样导入 CSV 或 XLSX？",
            body: "在「我的 → 数据管理 → 导入 CSV 账单」选择 CSV、TSV 或 XLSX 文件，检查字段映射和缺省币种后进入预览。预览会显示有效、异常、重复与未换算数量，并逐条说明异常行。只有点按确认后才会在单个事务中写入，写入前会先生成安全副本。"
        ),
        HelpTopic(
            id: "duplicates", icon: "doc.on.doc.fill",
            title: "确定重复、疑似重复和冲突是什么意思？",
            body: "内容与记录 ID 相同的确定重复会自动跳过。仅内容相似或来源 ID 相同的记录是疑似重复，默认导入，可在预览下方逐笔关闭。记录 ID 相同但内容不同的冲突默认不导入；若选择保留，会给新记录分配新的内部 ID，不会覆盖已有账单。"
        ),
        HelpTopic(
            id: "csv-columns", icon: "tablecells",
            title: "CSV 的列数不一致时怎么办？",
            body: "CSV 表头与每条记录的列数必须一致。金额内含逗号时，请用双引号括住（例如 \"1,234.56\"）；含换行或逗号的备注也一样。如果某条记录比表头多列或少列，导入会在写入前停止，并显示记录号、从文件第几行开始、表头列数与实际列数。请先修正文件或用表格软件重新导出。"
        ),
        HelpTopic(
            id: "data-boundary", icon: "lock.open.fill",
            title: "删除 App 或导出文件后数据在哪里？",
            body: "删除 App 会移除本机账本、设置与安全副本；你主动导出到其他位置的备份、CSV 文件不会被删除。账页没有开发者服务器副本，也没有账号可注销。导出前请确认文件保存位置和访问权限。"
        )
    ]

    static var totalTopics: Int { faq.count + backup.count + importExport.count }
}

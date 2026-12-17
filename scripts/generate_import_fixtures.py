"""Generate deterministic CSV/XLSX import fixtures for Personal Ledger."""
from datetime import date
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parents[1]
SAMPLES = ROOT / "docs/samples"
FIXTURES = ROOT / "PersonalLedgerTests/Fixtures"
SAMPLES.mkdir(exist_ok=True)
FIXTURES.mkdir(parents=True, exist_ok=True)

valid_csv = """日期,类型,金额,一级分类,二级分类,标签,商户,备注,来源ID
2026-03-01,支出,35.50,餐饮,早餐,家庭,早餐店,豆浆和包子,csv-1
2026-03-02,支出,28.00,餐饮,零食,工作,咖啡店,"咖啡, 可颂",csv-2
2026-03-03,收入,8500.00,工资,,,公司,三月工资,csv-3
2026-03-04,支出,5.00,交通,地铁,工作,,通勤,csv-4
"""
check_csv = """日期,类型,金额,一级分类,二级分类,标签,商户,备注,来源ID
2026-03-01,支出,35.50,餐饮,早餐,家庭,店A,早餐,src-1
2026-03-01,支出,35.50,餐饮,早餐,家庭,店A,早餐,src-1
2026-03-02,支出,20.00,宠物,猫粮,宠物,店B,猫粮,src-2
2026-13-40,支出,10.00,餐饮,早餐,,,,src-3
2026-03-03,转账,100.00,餐饮,早餐,,,,src-4
"""
(SAMPLES / "import-valid.csv").write_text(valid_csv, encoding="utf-8-sig")
(SAMPLES / "import-check.csv").write_text(check_csv, encoding="utf-8-sig")
(FIXTURES / "import-valid.csv").write_text(valid_csv, encoding="utf-8-sig")

headers = ["日期", "类型", "金额", "一级分类", "二级分类", "标签", "商户", "备注", "来源ID"]
rows = [
    ["2026-03-01", "支出", "35.50", "餐饮", "早餐", "家庭", "早餐店", "豆浆和包子", "xlsx-1"],
    ["2026-03-02", "支出", "20.00", "宠物", "猫粮", "宠物", "宠物店", "猫粮", "xlsx-2"],
    ["2026-03-03", "收入", "8500.00", "工资", "", "", "公司", "三月工资", "xlsx-3"],
]

def serial(d):
    return (date.fromisoformat(d) - date(1899, 12, 30)).days

strings = []
def sid(text):
    if text not in strings:
        strings.append(text)
    return strings.index(text)

sheet_rows = []
# Header row uses shared strings.
cells = []
for i, text in enumerate(headers):
    col = chr(ord('A') + i)
    cells.append(f'<c r="{col}1" t="s"><v>{sid(text)}</v></c>')
sheet_rows.append('<row r="1">' + ''.join(cells) + '</row>')
for r, row in enumerate(rows, start=2):
    cells = []
    for i, value in enumerate(row):
        col = chr(ord('A') + i)
        if i == 0:
            cells.append(f'<c r="{col}{r}" s="1"><v>{serial(value)}</v></c>')
        elif i == 2:
            cells.append(f'<c r="{col}{r}"><v>{escape(value)}</v></c>')
        elif value == "":
            continue
        else:
            cells.append(f'<c r="{col}{r}" t="s"><v>{sid(value)}</v></c>')
    sheet_rows.append(f'<row r="{r}">' + ''.join(cells) + '</row>')

NS = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
RNS = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
PNS = "http://schemas.openxmlformats.org/package/2006/relationships"
files = {
    "[Content_Types].xml": '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>
</Types>''',
    "_rels/.rels": f'''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="{PNS}"><Relationship Id="rId1" Type="{RNS}/officeDocument" Target="xl/workbook.xml"/></Relationships>''',
    "xl/workbook.xml": f'''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="{NS}" xmlns:r="{RNS}"><sheets><sheet name="账单" sheetId="1" r:id="rId1"/></sheets></workbook>''',
    "xl/_rels/workbook.xml.rels": f'''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="{PNS}">
<Relationship Id="rId1" Type="{RNS}/worksheet" Target="worksheets/sheet1.xml"/>
<Relationship Id="rId2" Type="{RNS}/styles" Target="styles.xml"/>
<Relationship Id="rId3" Type="{RNS}/sharedStrings" Target="sharedStrings.xml"/>
</Relationships>''',
    "xl/styles.xml": f'''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="{NS}">
<fonts count="1"><font/></fonts><fills count="1"><fill><patternFill patternType="none"/></fill></fills>
<borders count="1"><border/></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="14" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/></cellXfs>
</styleSheet>''',
    "xl/sharedStrings.xml": f'''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<sst xmlns="{NS}" count="{len(strings)}" uniqueCount="{len(strings)}">''' + ''.join(f'<si><t>{escape(s)}</t></si>' for s in strings) + '</sst>',
    "xl/worksheets/sheet1.xml": f'''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="{NS}"><sheetData>{''.join(sheet_rows)}</sheetData></worksheet>''',
}
for target in [SAMPLES / "import-valid.xlsx", FIXTURES / "import-valid.xlsx"]:
    with ZipFile(target, "w", ZIP_DEFLATED) as z:
        for name, content in files.items():
            z.writestr(name, content.encode("utf-8"))
print("generated CSV/XLSX fixtures", len(strings), "strings")

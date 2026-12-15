#!/usr/bin/env python3
"""生成 Sources/SolarTermData.swift —— 1950-2100 年二十四节气交节时刻（北京时间）。

原理：节气定义为太阳视黄经每 15° 的等分点（春分 0°、清明 15° … 惊蛰 345°）。
用 ephem 计算太阳视黄经，从粗略初值出发做牛顿迭代求根，得到精确到秒的时刻。

依赖：pip3 install ephem
用法：python3 tools/gen_terms.py
"""

import datetime
import math
import os

import ephem

UTC8 = datetime.timezone(datetime.timedelta(hours=8))
FIRST_YEAR, LAST_YEAR = 1950, 2100

# 按太阳黄经排列：春分 0° 起，每个 +15°
LONGITUDE_NAMES = [
    "春分", "清明", "谷雨", "立夏", "小满", "芒种", "夏至", "小暑",
    "大暑", "立秋", "处暑", "白露", "秋分", "寒露", "霜降", "立冬",
    "小雪", "大雪", "冬至", "小寒", "大寒", "立春", "雨水", "惊蛰",
]

# 生成的数组按公历时间先后排列：小寒 … 冬至
CHRONOLOGICAL = [
    "小寒", "大寒", "立春", "雨水", "惊蛰", "春分", "清明", "谷雨",
    "立夏", "小满", "芒种", "夏至", "小暑", "大暑", "立秋", "处暑",
    "白露", "秋分", "寒露", "霜降", "立冬", "小雪", "大雪", "冬至",
]


def apparent_longitude(date) -> float:
    """太阳视黄经（度），含章动与光行差的影响。"""
    d = ephem.Date(date)
    sun = ephem.Sun(d)
    equatorial = ephem.Equatorial(sun.ra, sun.dec, epoch=d)
    ecliptic = ephem.Ecliptic(equatorial, epoch=d)
    return math.degrees(ecliptic.lon) % 360.0


def solve(target: float, guess) -> ephem.Date:
    """牛顿迭代：求太阳视黄经等于 target 的时刻。"""
    d = ephem.Date(guess)
    for _ in range(30):
        diff = (target - apparent_longitude(d) + 180.0) % 360.0 - 180.0
        if abs(diff) < 1e-8:
            break
        d = ephem.Date(d + diff / 0.98564736)  # 太阳黄经日均变化约 0.9856°
    return d


def year_terms(year: int):
    """返回该年 24 个节气的 (datetime, 名称, 黄经)，按时间排序。"""
    out = []
    for i, name in enumerate(LONGITUDE_NAMES):
        target = (i * 15) % 360
        # 初值：春分约在 3 月 20 日，此后每节气约 15.2184 天
        approx = datetime.datetime(year, 3, 20, 12, tzinfo=UTC8) + datetime.timedelta(days=15.2184 * i)
        approx = approx.replace(year=year)
        moment = solve(target, ephem.Date(approx.astimezone(datetime.timezone.utc).replace(tzinfo=None)))
        dt = moment.datetime().replace(tzinfo=datetime.timezone.utc).astimezone(UTC8)
        out.append((dt, name, target))
    out.sort(key=lambda item: item[0])
    return out


def main():
    rows = []
    for year in range(FIRST_YEAR, LAST_YEAR + 1):
        terms = year_terms(year)
        names = [name for _, name, _ in terms]
        assert names == CHRONOLOGICAL, f"{year} 年顺序异常: {names}"
        stamps = [int(dt.timestamp()) for dt, _, _ in terms]
        rows.append("        [%s]," % ", ".join(str(s) for s in stamps))

    swift = """// 二十四节气精确时刻（北京时间 UTC+8），由天文算法（太阳视黄经）计算，1950–2100
// 每年 24 个时刻，按公历时间先后排列：小寒 … 冬至
// 由 tools/gen_terms.py 生成，请勿手工修改
enum SolarTermData {
    static let firstYear = %d
    static let moments: [[Int]] = [
%s
    ]
}
""" % (FIRST_YEAR, "\n".join(rows))

    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    path = os.path.join(root, "Sources", "SolarTermData.swift")
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(swift)
    print(f"wrote {path}: {len(rows)} 年 / {len(rows) * 24} 个节气")


if __name__ == "__main__":
    main()

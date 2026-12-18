"""
직종별 수도권 집중도: 연도에 따라 순위·격차가 유지되는지 확인하는 그래프와 통계

[입력 자료] long 형태 CSV, 한 행 = 직종 x 연도
    직종,연도,집중도,취업자수
    정보 통신 전문가 및 기술직,2013,0.84,512000
    ...
  - 집중도  : 해당 직종 취업자 중 수도권 취업자 비율 (0~1)
  - 취업자수 : 선택. 있으면 '전체' 집중도를 취업자 가중평균으로 계산,
              없으면 직종 단순평균으로 계산

[출력]
  fig_dumbbell.png  : 시작연도 vs 마지막연도 집중도 비교 (상위·하위 10개 직종)
  fig_trend.png     : 주요 직종의 연도별 집중도 추이
  fig_rank.png      : 상위·하위 직종의 연도별 순위 추이
  콘솔 출력          : 순위 상관계수, 분산 분해 결과 (본문에 넣을 수치)
"""

import platform

import matplotlib.pyplot as plt
import pandas as pd
from matplotlib import font_manager

# ---------------------------------------------------------------- 설정
CSV_PATH = "occ_concentration.csv"   # 자료 파일 경로
ENCODING = "utf-8-sig"               # 한글 깨지면 "cp949"
COL_OCC, COL_YEAR, COL_C, COL_N = "직종", "연도", "집중도", "취업자수"
TOP_N = 10                           # 상위·하위 몇 개 직종
N_HIGHLIGHT = 3                      # 추이 그림에서 강조할 상위·하위 직종 수


def set_korean_font():
    candidates = {"Windows": ["Malgun Gothic"],
                  "Darwin": ["AppleGothic", "Apple SD Gothic Neo"]}.get(
        platform.system(), []) + ["NanumGothic", "Noto Sans CJK KR",
                                  "WenQuanYi Zen Hei"]
    installed = {f.name for f in font_manager.fontManager.ttflist}
    for name in candidates:
        if name in installed:
            plt.rcParams["font.family"] = name
            break
    plt.rcParams["axes.unicode_minus"] = False


def load(path):
    df = pd.read_csv(path, encoding=ENCODING)
    df[COL_YEAR] = df[COL_YEAR].astype(int)
    return df


def overall_by_year(df):
    """연도별 전체 집중도 (취업자수 있으면 가중평균)."""
    if COL_N in df.columns:
        g = df.assign(_w=df[COL_C] * df[COL_N]).groupby(COL_YEAR)
        return g["_w"].sum() / g[COL_N].sum()
    return df.groupby(COL_YEAR)[COL_C].mean()


def spearman(a, b):
    """순위 상관계수 (scipy 없이 계산)."""
    return a.rank().corr(b.rank())


# ---------------------------------------------------------------- 통계
def report_stats(df, wide):
    years = sorted(wide.columns)
    y0, y1 = years[0], years[-1]

    print("=" * 60)
    print(f"분석 기간: {y0}~{y1}, 직종 수: {len(wide)}")

    # 1) 순위 안정성
    rho = spearman(wide[y0], wide[y1])
    rho_each = {y: spearman(wide[y0], wide[y]) for y in years[1:]}
    rank0, rank1 = wide[y0].rank(ascending=False), wide[y1].rank(ascending=False)
    mean_shift = (rank0 - rank1).abs().mean()
    print("\n[1] 순위 안정성")
    print(f"  {y0} vs {y1} 스피어만 순위상관: {rho:.3f}")
    print(f"  {y0} 대비 각 연도 순위상관 최솟값: {min(rho_each.values()):.3f}")
    print(f"  {y0}->{y1} 평균 순위 변동: {mean_shift:.1f}계단 (직종 {len(wide)}개 중)")

    # 2) 분산 분해: 전체 분산 = 직종 간 + 직종 내(연도 변동)
    d = df[[COL_OCC, COL_YEAR, COL_C]].dropna()
    occ_mean = d.groupby(COL_OCC)[COL_C].transform("mean")
    year_mean = d.groupby(COL_YEAR)[COL_C].transform("mean")
    grand = d[COL_C].mean()
    total = ((d[COL_C] - grand) ** 2).sum()
    between_occ = ((occ_mean - grand) ** 2).sum()
    between_year = ((year_mean - grand) ** 2).sum()
    within = total - between_occ
    print("\n[2] 분산 분해")
    print(f"  직종 간 차이가 설명하는 비율 (= 직종 더미 R²): {between_occ / total:.1%}")
    print(f"  연도 간 차이가 설명하는 비율 (= 연도 더미 R²): {between_year / total:.1%}")
    print(f"  직종 내 연도별 변동 비율                    : {within / total:.1%}")

    # 3) 직종별 변화 폭
    change = (wide[y1] - wide[y0])
    print("\n[3] 직종별 집중도 변화 (마지막 - 시작)")
    print(f"  평균 {change.mean():+.3f}, 최소 {change.min():+.3f}, 최대 {change.max():+.3f}")
    print(f"  직종 간 범위(최대-최소): {y0} {wide[y0].max() - wide[y0].min():.2f} "
          f"-> {y1} {wide[y1].max() - wide[y1].min():.2f}")

    print("\n[본문 예시 문장]")
    print(f"  {y0}년과 {y1}년 직종별 수도권 집중도의 스피어만 순위상관계수는 "
          f"{rho:.2f}로 나타났으며, 전체 분산 중 직종 간 차이가 "
          f"{between_occ / total:.1%}, 연도 간 차이가 {between_year / total:.1%}를 "
          f"설명하였다.")
    print("=" * 60)


# ---------------------------------------------------------------- 그림
def pick_top_bottom(wide, n):
    avg = wide.mean(axis=1).sort_values(ascending=False)
    return avg, list(avg.index[:n]), list(avg.index[-n:])


def fig_dumbbell(wide, overall, out="fig_dumbbell.png"):
    years = sorted(wide.columns)
    y0, y1 = years[0], years[-1]
    avg, top, bottom = pick_top_bottom(wide, TOP_N)
    occs = top + [None] + bottom             # None = 상위/하위 구분용 빈 줄

    fig, ax = plt.subplots(figsize=(9, 9))
    ypos = list(range(len(occs)))[::-1]
    for y, occ in zip(ypos, occs):
        if occ is None:
            ax.axhline(y, color="#bbbbbb", lw=0.8)
            continue
        a, b = wide.loc[occ, y0], wide.loc[occ, y1]
        ax.plot([a, b], [y, y], color="#999999", lw=1.5, zorder=1)
        ax.scatter(a, y, s=45, facecolor="white", edgecolor="black", zorder=2)
        ax.scatter(b, y, s=45, color="black", zorder=3)

    ax.set_yticks([y for y, o in zip(ypos, occs) if o])
    ax.set_yticklabels([o for o in occs if o])
    ax.axvline(overall[y1], ls="--", color="black", lw=1)
    ax.text(overall[y1] + 0.01, -0.9, f"전체({y1}) {overall[y1]:.2f}", fontsize=9)
    ax.set_xlim(0, 1)
    ax.set_ylim(-1.2, len(occs) - 0.3)
    ax.set_xlabel("수도권 집중도")
    ax.scatter([], [], facecolor="white", edgecolor="black", label=f"{y0}년")
    ax.scatter([], [], color="black", label=f"{y1}년")
    ax.legend(loc="lower right", frameon=False)
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    fig.tight_layout()
    fig.savefig(out, dpi=300)
    plt.close(fig)
    print(f"저장: {out}")


def fig_trend(wide, overall, out="fig_trend.png"):
    years = sorted(wide.columns)
    avg, top, bottom = pick_top_bottom(wide, N_HIGHLIGHT)
    highlight = top + bottom

    fig, ax = plt.subplots(figsize=(10, 6))
    for occ in wide.index:                       # 전체 직종: 연한 배경선
        if occ not in highlight:
            ax.plot(years, wide.loc[occ, years], color="#dddddd", lw=0.8, zorder=1)

    styles = ["-", "--", ":"]
    for i, occ in enumerate(highlight):
        color = "#222222" if occ in top else "#888888"
        ax.plot(years, wide.loc[occ, years], color=color, lw=1.8,
                ls=styles[i % N_HIGHLIGHT], marker="o", ms=3, label=occ, zorder=3)
    ax.plot(years, overall[years], color="black", lw=1, ls="-.",
            label="전체", zorder=2)

    ax.set_xticks(years)
    ax.set_ylim(0, 1)
    ax.set_xlabel("연도")
    ax.set_ylabel("수도권 집중도")
    ax.legend(loc="center left", bbox_to_anchor=(1.01, 0.5), frameon=False, fontsize=9)
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    fig.tight_layout()
    fig.savefig(out, dpi=300, bbox_inches="tight")
    plt.close(fig)
    print(f"저장: {out}")


def fig_rank(wide, out="fig_rank.png"):
    """상위·하위 직종의 연도별 순위 (1위 = 가장 집중)."""
    years = sorted(wide.columns)
    ranks = wide.rank(ascending=False)
    avg, top, bottom = pick_top_bottom(wide, N_HIGHLIGHT)
    n = len(wide)

    fig, ax = plt.subplots(figsize=(10, 6))
    for occ in wide.index:
        if occ not in top + bottom:
            ax.plot(years, ranks.loc[occ, years], color="#e5e5e5", lw=0.8, zorder=1)
    for occ in top + bottom:
        color = "#222222" if occ in top else "#888888"
        ax.plot(years, ranks.loc[occ, years], color=color, lw=1.8, marker="o",
                ms=3, zorder=3)
        ax.text(years[-1] + 0.2, ranks.loc[occ, years[-1]], occ,
                va="center", fontsize=8, color=color)

    ax.invert_yaxis()
    ax.set_xticks(years)
    ax.set_xlim(years[0] - 0.3, years[-1] + 0.3)
    ax.set_ylim(n + 1, 0)
    ax.set_xlabel("연도")
    ax.set_ylabel(f"수도권 집중도 순위 (전체 {n}개 직종)")
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    fig.tight_layout()
    fig.savefig(out, dpi=300, bbox_inches="tight")
    plt.close(fig)
    print(f"저장: {out}")


# ---------------------------------------------------------------- 실행
if __name__ == "__main__":
    set_korean_font()
    df = load(CSV_PATH)
    wide = df.pivot_table(index=COL_OCC, columns=COL_YEAR, values=COL_C)
    wide = wide.dropna()     # 모든 연도에 값이 있는 직종만 사용
    overall = overall_by_year(df)

    report_stats(df, wide)
    fig_dumbbell(wide, overall)
    fig_trend(wide, overall)
    fig_rank(wide)

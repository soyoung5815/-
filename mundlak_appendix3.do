*==============================================================
* 부록 3: Mundlak 다항로짓모형 (모형 B, C) 평균한계효과
*  - YP2007, YP2021 차례로 실행
*  - 결과 dy/dx와 Std. err.에 100을 곱하면 %p 값
*  - outcome(2) = 수도권 이동, outcome(1) = 다른 비수도권 이동
*  - at(female=...) 결과: 1._at = 남성, 2._at = 여성
*==============================================================
clear all
set more off
cd "C:\Users\soyou\OneDrive\바탕 화면\추가분석"

foreach panel in yp2007 yp2021 {

    use "`panel'_rev.dta", clear
    di as result _n "============ `panel' ============"

    * ---- 변수 만들기
    if "`panel'" == "yp2007" {
        capture drop married
        gen married = (marital==2) if !missing(marital)
        capture drop edu3
        gen edu3 = cond(edu<=2,1,cond(edu==3,2,3)) if !missing(edu)
    }
    gen lnw10   = lwage*10
    gen hours10 = hours/10
    gen conc10  = Co_mid_t0*10
    gen c10f    = conc10*female
    tab survey_year, gen(yr)

    * ---- 개인 평균 (Mundlak)
    foreach v in lnw10 hours10 firmsize regular conc10 c10f married yr2 yr3 {
        bysort sampid: egen m_`v' = mean(`v')
    }

    local X  lnw10 hours10 firmsize regular c.conc10##i.female age married i.edu3 i.survey_year
    local MB m_lnw10 m_hours10 m_firmsize m_regular m_conc10 m_c10f m_married
    local MC `MB' m_yr2 m_yr3

    foreach M in B C {
        di as result _n "------ `panel' 모형 `M' ------"
        mlogit dest3 `X' `M`M'', baseoutcome(0) vce(cluster sampid)

        * 일자리 조건과 집중도(전체)
        margins, dydx(lnw10 hours10 firmsize regular conc10) predict(outcome(2))
        margins, dydx(lnw10 hours10 firmsize regular conc10) predict(outcome(1))

        * 집중도 성별 (1._at = 남성, 2._at = 여성)
        margins, dydx(conc10) at(female=(0 1)) predict(outcome(2))
        margins, dydx(conc10) at(female=(0 1)) predict(outcome(1))
    }
}

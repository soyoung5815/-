/*==========================================================================
  비수도권 청년의 일자리 조건·직종별 수도권 집중도와 이동: 다항로짓 분석
  - 표 4-3 (평균한계효과), 그림 4-1 (계수), 성별 집중도 효과, 점검
  - 자료: YP2007·YP2021을 합친 개인-연도 자료 (cohort = 2007 / 2021)
  ※ 변수명은 예시입니다. "설정" 부분만 실제 변수명으로 바꾸면 됩니다.
==========================================================================*/

clear all
set more off
version 16

*-------------------------------------------------------------- 설정
global DATA   "analysis.dta"     // 분석 자료
global OUT    "results"          // 결과 저장 폴더
cap mkdir "$OUT"

* 변수명
global MOVE   move        // 0=같은 시도 유지, 1=다른 비수도권 이동, 2=수도권 이동
global UNIT   wage_unit   // 급여 단위 (1 연봉, 2 월평균, 3 주당, 4 일당, 5 시간당)
                          //   YP2007: b224 / YP2021: c168a
global AMT    wage_amt    // 급여 금액(만원)  YP2007: b225 / YP2021: c168b
global HREG   hours_reg   // 주당 정규 근로시간
global HOVER  hours_over  // 주당 초과 근로시간
global SIZE   firmsize    // 사업체 규모 (9개 구간, 1~9)
global REG    regular     // 상용직 = 1
global FEM    female      // 여성 = 1
global CONC   conc        // 직종별 수도권 집중도 (원지표, 0~1)
global OCC    occ         // 직종 코드 (군집 단위)
global CTRL   "age i.married i.edu"   // 통제변수
global W      ""          // 가중치 쓰면 예: "[pw=wt]", 안 쓰면 비워둠

* 필요한 패키지 (최초 1회)
cap which coefplot
if _rc ssc install coefplot

*-------------------------------------------------------------- 1. 변수 생성
use "$DATA", clear

* 1-1) 근로시간 = 정규 + 초과
gen hours = $HREG + cond(missing($HOVER), 0, $HOVER)

* 1-2) 월평균 임금: 두 패널에 같은 공식 적용
gen amt = $AMT if $AMT < 9090908          // 응답거절·모름 제거
gen wage_m = .
replace wage_m = amt/12             if $UNIT==1   // 연봉
replace wage_m = amt                if $UNIT==2   // 월평균
replace wage_m = amt*4.345          if $UNIT==3   // 주당
replace wage_m = amt*hours*4.345    if $UNIT==5   // 시간당
* 일당(4)은 근로일수 정보가 없어 제외
replace wage_m = . if wage_m <= 0

* 1-3) 단위 변환 (추정 전)
gen lnw10   = 10*ln(wage_m)     // 1단위 = 로그 임금 0.1 (임금 약 10%)
gen conc10  = 10*$CONC          // 1단위 = 집중도 0.1
gen hours10 = hours/10          // 1단위 = 주당 10시간

label var lnw10   "로그 임금"
label var hours10 "근로시간"
label var $SIZE   "사업체 규모"
label var $REG    "상용직"
label var conc10  "집중도"

* 1-4) 분석 표본: 주요 변수 결측 없는 관측치
gen byte insample = !missing($MOVE, lnw10, hours10, $SIZE, $REG, conc10, $FEM)
keep if insample
save "$OUT/analysis_ready.dta", replace

*-------------------------------------------------------------- 2. 추정·평균한계효과
* 결과를 모아 둘 파일 (표 4-3용)
tempname H
postfile `H' int cohort byte outcome str20 var double(b se p) ///
    using "$OUT/ame_results.dta", replace

foreach c in 2007 2021 {
    use "$OUT/analysis_ready.dta" if cohort==`c', clear

    di _n "======== YP`c' ========"
    tab $MOVE
    tab $FEM

    * 2-1) 다항로짓 (기준범주 0 = 같은 시도 유지, 직종 단위 군집표준오차)
    mlogit $MOVE lnw10 hours10 $SIZE $REG c.conc10##i.$FEM $CTRL $W, ///
        baseoutcome(0) vce(cluster $OCC)
    estimates store m`c'

    * 2-2) 여성의 집중도 계수 (= 집중도 + 집중도×여성)
    foreach j in 1 2 {
        di _n "-- 여성 집중도 계수, outcome `j' --"
        lincom [`j']conc10 + [`j']1.$FEM#c.conc10
    }

    * 2-3) 평균한계효과 (%p로 저장)
    foreach j in 1 2 {
        * 일자리 조건 (전체 표본 평균)
        margins, dydx(lnw10 hours10 $SIZE $REG) predict(outcome(`j'))
        matrix T = r(table)
        local names : colnames T
        local k = 1
        foreach v of local names {
            local v = subinstr("`v'", "1.", "", .)
            post `H' (`c') (`j') ("`v'") (100*T[1,`k']) (100*T[2,`k']) (T[4,`k'])
            local ++k
        }

        * 집중도: 실제 남성·여성 하위표본별 평균  ← over() 방식
        margins, dydx(conc10) over($FEM) predict(outcome(`j'))
        matrix T = r(table)
        post `H' (`c') (`j') ("conc_male")   (100*T[1,1]) (100*T[2,1]) (T[4,1])
        post `H' (`c') (`j') ("conc_female") (100*T[1,2]) (100*T[2,2]) (T[4,2])

        * 집중도: 전체 표본 평균 (같은 모형)
        margins, dydx(conc10) predict(outcome(`j'))
        matrix T = r(table)
        post `H' (`c') (`j') ("conc_all")    (100*T[1,1]) (100*T[2,1]) (T[4,1])
    }

    * 2-4) 표본 정보
    count if $MOVE==1
    post `H' (`c') (1) ("n_move") (r(N)) (.) (.)
    count if $MOVE==2
    post `H' (`c') (2) ("n_move") (r(N)) (.) (.)
    post `H' (`c') (0) ("n_obs") (e(N)) (.) (.)

    * 2-5) 점검: 전체 = 남녀 하위표본 값의 가중평균인가?
    *      (over() 방식이고 가중치가 없으면 정확히 일치해야 함)
    qui sum $FEM if e(sample)
    local sh_f = r(mean)
    di _n "여성 비중 = " %5.3f `sh_f'
}
postclose `H'

*-------------------------------------------------------------- 3. 표 4-3 정리·내보내기
use "$OUT/ame_results.dta", clear

gen stars = cond(p<.01,"***", cond(p<.05,"**", cond(p<.1,"*","")))
gen cell  = string(b,"%5.2f") + stars if !inlist(var,"n_move","n_obs")
replace cell = string(b,"%9.0fc") if inlist(var,"n_move","n_obs")
gen se_cell = "(" + string(se,"%5.2f") + ")" if !missing(se)

* 점검: 남녀 가중평균 vs 전체
preserve
    keep if inlist(var,"conc_male","conc_female","conc_all")
    keep cohort outcome var b
    reshape wide b, i(cohort outcome) j(var) string
    di _n "※ 여성 비중을 넣어 확인: 남성×(1-s) + 여성×s = 전체 ?"
    list, noobs
restore

* 엑셀로 (행 = 변수, 열 = 코호트×이동유형)
gen col = "Y" + string(cohort) + "_o" + string(outcome)
keep var col cell se_cell
reshape wide cell se_cell, i(var) j(col) string
gen order = .
local i = 1
foreach v in lnw10 hours10 $SIZE $REG conc_male conc_female conc_all n_move n_obs {
    replace order = `i' if var=="`v'"
    local ++i
}
sort order
drop order
export excel using "$OUT/table4_3_ame.xlsx", firstrow(variables) replace

*-------------------------------------------------------------- 4. 그림 4-1 (계수, 95% 신뢰구간)
local labs lnw10="로그 임금" hours10="근로시간" $SIZE="사업체 규모" ///
    $REG="상용직" conc10="집중도" 1.$FEM#c.conc10="집중도×여성"

foreach j in 1 2 {
    local ttl = cond(`j'==1, "다른 비수도권 이동", "수도권 이동")
    local kv `j':lnw10 `j':hours10 `j':$SIZE `j':$REG `j':conc10 `j':1.$FEM#c.conc10
    coefplot (m2007, keep(`kv') label(YP2007) msymbol(O) mcolor(black) ciopts(lcolor(black))) ///
             (m2021, keep(`kv') label(YP2021) msymbol(Sh) mcolor(black) ciopts(lcolor(black))), ///
        coeflabels(`labs') ///
        xline(0, lpattern(dash) lcolor(gs8)) levels(95) ///
        title("`ttl'") xtitle("계수 (같은 시도 거주 대비 로그 오즈)") ///
        legend(rows(1) position(6)) graphregion(color(white)) ///
        name(g`j', replace)
}
graph combine g1 g2, rows(1) graphregion(color(white)) xsize(10) ysize(5)
graph export "$OUT/fig4_1_coef.png", width(2400) replace

*-------------------------------------------------------------- 5. 강건성: 월평균 단위 응답자만
use "$OUT/analysis_ready.dta", clear
foreach c in 2007 2021 {
    di _n "======== 강건성 (월평균 응답자) YP`c' ========"
    mlogit $MOVE lnw10 hours10 $SIZE $REG c.conc10##i.$FEM $CTRL $W ///
        if cohort==`c' & $UNIT==2, baseoutcome(0) vce(cluster $OCC)
    margins, dydx(conc10) over($FEM) predict(outcome(2))
}

di _n "완료: $OUT 폴더에 table4_3_ame.xlsx, fig4_1_coef.png 저장"

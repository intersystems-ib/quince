Class Rugby.Test.MonthlyPayroll Extends %RegisteredObject
{
ClassMethod Assert(ok As %Boolean, text As %String) { do ##class(Rugby.Test.Suite).Assert(ok,text) }
ClassMethod Run()
{
    do ..References(),..Rosters(),..Offers()
    for amount=3000,10000,80000,200000,700000,4500000 {
        set week=##class(Rugby.Service.MonthlyPayroll).Weekly(amount)
        do ..Assert($zabs(##class(Rugby.Service.Payroll).Monthly(week)-amount)<=3,"Monthly/weekly conversion differs by at most three cents at Spanish and French wage levels")
    }
}
ClassMethod References()
{
    for rank=1,3,4,7,8,10 {
        set c={"competitionId":416,"qualityReferenceRank":(rank)},b=##class(Rugby.Service.Payroll).Band(c)
        if rank<=3 { set low=85000,high=240000,tier="honor-high" }
        elseif rank<=7 { set low=80000,high=200000,tier="honor-middle" }
        else { set low=45000,high=140000,tier="honor-low" }
        do ..Assert((b.monthlyMin=low)&&(b.monthlyMax=high)&&(b.tier=tier),"Honor reference follows club quality, including tier boundaries")
    }
    for division=416,417,1401,1402 {
        set c={"competitionId":(division),"competition":"reference","qualityReferenceRank":5},b=##class(Rugby.Service.Payroll).Band(c,"academy"),french=##class(Rugby.Service.Leagues).French(division)
        do ..Assert((b.monthlyMin=$select(division=1401:60000,division=1402:35000,1:3000))&&(b.monthlyMax=$select(division=1401:180000,division=1402:105000,1:10000)),"Academy reference distinguishes Spanish and French pay scales")
        set b=##class(Rugby.Service.Payroll).Band(c)
        if division=417 do ..Assert((b.monthlyMin=30000)&&(b.monthlyMax=110000),"Elite keeps its own monthly reference")
        if french do ..Assert((b.monthlyMin=$select(division=1401:800000,1:300000))&&(b.monthlyMax=$select(division=1401:4500000,1:1500000)),"Top 14 and Pro D2 have separate senior references")
        do ..Assert((##class(Rugby.Service.Payroll).Monthly(b.weeklyMin)>=b.monthlyMin)&&(##class(Rugby.Service.Payroll).Monthly(b.weeklyMax)<=b.monthlyMax),"Rounded reference endpoints remain within their monthly band")
    }
}
ClassMethod Rosters()
{
    set clubs=##class(Rugby.Service.Store).All("Club"),seen={}
    for i=0:1:clubs.%Size()-1 {
        set c=clubs.%Get(i),players=##class(Rugby.Service.Store).All("Player","clubId",c.id),senior=0,academy=0,minimum=999999999,maximum=0,snapshot=players.%ToJSON()
        for j=0:1:players.%Size()-1 {
            set p=players.%Get(j),amount=##class(Rugby.Service.MonthlyPayroll).Value(p)
            do ..Assert((amount>0)&&(amount=(amount\1))&&(p.%Get("monthlyWage")=amount),"Contracts store positive integer monthly cents: "_c.id_" "_p.id)
            if p.category="academy" { set academy=academy+amount }
            else { set senior=senior+amount,minimum=$select(amount<minimum:amount,1:minimum),maximum=$select(amount>maximum:amount,1:maximum) }
        }
        do ..Assert(maximum>minimum,"Senior salaries vary within each roster: "_c.id)
        // Expanded real squads share a preserved payroll pool; reference bands are not contract floors.
        if c.%IsDefined("ferRosterMonthlyBudget") do ..Assert(senior=c.ferRosterMonthlyBudget,"Expanded Spanish squads preserve their senior monthly payroll: "_c.id)
        if c.%IsDefined("lnrRosterMonthlyBudget") do ..Assert(senior=c.lnrRosterMonthlyBudget,"Redistributed French squads preserve their senior monthly payroll: "_c.id)
        set totals=##class(Rugby.Service.MonthlyPayroll).Totals(c.id),s=##class(Rugby.Service.Payroll).Summary(c.id)
        do ..Assert((totals.senior=senior)&&(totals.academy=academy)&&(s.monthlyPlayers=senior+academy),"Roster, payroll and finance agree on monthly salary totals: "_c.id)
        do ..Assert((##class(Rugby.Service.Payroll).Used(c.id)=##class(Rugby.Service.MonthlyPayroll).Weekly(totals.players))&&(s.weeklyPlayers=##class(Rugby.Service.Payroll).Used(c.id)),"Salary limits and compatibility summaries use the authoritative monthly contracts: "_c.id)
        do ..Assert((s.budget=s.budgetReference)&&(s.paymentsPerYear=12)&&(s.payPeriod="monthly")&&(s.annualSenior+s.annualAcademy=s.annualPlayers),"Annual projections reconcile both categories under twelve monthly payments: "_c.id)
        if c.competitionId=1401 do ..Assert((totals.players*12)<=c.regulatorySalaryCap,"Top 14 initial player payroll respects the club regulatory cap: "_c.id)
        if c.competitionId=1402 do ..Assert((totals.senior*12)<=(##class(Rugby.Service.Finance).Budget(c)*.43),"Pro D2 initial senior payroll respects its 43 percent operating allocation: "_c.id)
        if 'seen.%IsDefined(c.competitionId) {
            do seen.%Set(c.competitionId,1)
            do ..QualityReference(c)
            if ##class(Rugby.Service.Leagues).French(c.competitionId) do ..FrenchReference(c)
        }
        set profile=##class(Rugby.Service.Development).FreeProfile(players.%Get(0))
        do ..Assert(profile.monthlyWage=##class(Rugby.Service.MonthlyPayroll).Value(players.%Get(0)),"Player profiles retain exact monthly contract amounts")
        do ..Assert(snapshot=##class(Rugby.Service.Store).All("Player","clubId",c.id).%ToJSON(),"Reading unified salary references never reprices signed contracts: "_c.id)
    }
    for division=416,417,1401,1402 { do ..Assert(seen.%IsDefined(division),"Salary checks cover league "_division) }
}
ClassMethod QualityReference(c As %DynamicObject)
{
    set catalog=##class(Rugby.Service.Development).Catalog()
    for category="senior","academy" {
        set samples=[],target=c.%Get($select(category="academy":"qualityAcademyTarget",1:"qualitySeniorTarget"),60),band=##class(Rugby.Service.Payroll).Band(c,category,10)
        for offset=-10,0,10 {
            set attrs={}
            for i=0:1:catalog.%Size()-1 { do attrs.%Set(catalog.%Get(i).id,target+offset) }
            set p={"position":10,"attributes":(attrs)},monthly=##class(Rugby.Service.Payroll).ReferenceMonthly(p,c.id,category),weekly=##class(Rugby.Service.Payroll).Reference(p,c.id,category)
            do samples.%Push(monthly)
            do ..Assert((monthly>=band.monthlyMin)&&(monthly<=band.monthlyMax)&&($zabs(##class(Rugby.Service.Payroll).Monthly(weekly)-monthly)<=3),"Every league and category uses monthly reference ranges with a compatible weekly equivalent")
        }
        do ..Assert((samples.%Get(0)=band.monthlyMin)&&(samples.%Get(2)=band.monthlyMax)&&(samples.%Get(0)<samples.%Get(1))&&(samples.%Get(1)<samples.%Get(2)),"Quality moves salary from the lower reference to the upper reference consistently across leagues")
    }
}
ClassMethod FrenchReference(c As %DynamicObject)
{
    set annual="245000,247000,260000,290000,302000,242000,242000,296000,261000,343000,223000,271000,271000,223000,251000",attrs={},catalog=##class(Rugby.Service.Development).Catalog()
    for i=0:1:catalog.%Size()-1 { do attrs.%Set(catalog.%Get(i).id,c.qualitySeniorTarget) }
    for position=1:1:15 {
        set p={"position":(position),"attributes":(attrs)},wage=##class(Rugby.Service.Payroll).Reference(p,c.id),expected=+$piece(annual,",",position)*100/12*$select(c.competitionId=1401:1,1:.36)
        do ..Assert($zabs(##class(Rugby.Service.Payroll).Monthly(wage)-expected)<=3,"French reference converts annual positional pay to monthly pay at the league scale: "_c.competitionId_" position "_position)
    }
}
ClassMethod Offers()
{
    set players=##class(Rugby.Service.Transfers).Market(),p=players.%Get(0),n=##class(Rugby.Service.Transfers).Open(p.id,{"version":(p.version)},"monthly-offer-open"),raw=##class(Rugby.Service.Store).Get("Negotiation",n.id),raw.reservationWage=40000,raw.askingWeeklyWage=50000
    do ##class(Rugby.Service.Store).Put("Negotiation",raw)
    set c=##class(Rugby.Service.Store).Get("Club",##class(Rugby.Service.Store).ManagedClub()),years=##class(Rugby.Service.ContractTerms).Preferred((c.day-p.birthDay)\365,p.id),body={"version":(raw.version),"monthlyWage":200000,"contractYears":(years)}
    set n=##class(Rugby.Service.Transfers).Offer(n.id,body,"monthly-offer"),again=##class(Rugby.Service.Transfers).Offer(n.id,body,"monthly-offer")
    do ..Assert((n.status="agreed")&&(n.agreedMonthlyWage=200000)&&(n.agreedWeeklyWage=46154)&&(n.%ToJSON()=again.%ToJSON()),"A monthly offer preserves exact monthly cents, the weekly equivalent and retry idempotency")
}
}

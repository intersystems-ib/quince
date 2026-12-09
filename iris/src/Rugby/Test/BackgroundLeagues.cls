Class Rugby.Test.BackgroundLeagues Extends %RegisteredObject
{
ClassMethod Assert(ok As %Boolean, text As %String) { do ##class(Rugby.Test.Suite).Assert(ok,text) }
ClassMethod Run()
{
    set day=##class(Rugby.Service.SeasonCalendar).Day("2026-09-10"),own=##class(Rugby.Service.Store).Get("Club","c1"),clubs=##class(Rugby.Service.Store).All("Club"),foreign="",local=""
    for i=0:1:clubs.%Size()-1 {
        set c=clubs.%Get(i)
        if c.id=own.id continue
        if c.competitionId=own.competitionId { set local=c } else { set foreign=c }
    }
    do ##class(Rugby.Service.Store).BeginRequest()
    do ..Assert(##class(Rugby.Service.LeagueDetail).Detailed(local,day)&&('##class(Rugby.Service.LeagueDetail).Detailed(foreign,day)),"Full simulation is scoped to the managed division")
    set f={"id":"background-friendly","clubId":"c1","homeId":"c1","awayId":(foreign.id),"date":"2026-09-12","day":(day+2),"stage":"friendly","status":"scheduled","matchId":""}
    do ##class(Rugby.Service.Store).Put("Fixture",f)
    do ..Assert(##class(Rugby.Service.LeagueDetail).Detailed(foreign,day),"An upcoming cross-league opponent receives full detail")
    do ..Assert('##class(Rugby.Service.LeagueDetail).Detailed(foreign,day+3),"Opponent detail expires after the match")
    set originalDivision=own.competitionId,own.competitionId=foreign.competitionId
    do ##class(Rugby.Service.Store).Put("Club",own)
    do ..Assert(##class(Rugby.Service.LeagueDetail).Detailed(foreign,day+3)&&('##class(Rugby.Service.LeagueDetail).Detailed(local,day+3)),"Promotion or relegation immediately changes the detailed division")
    set own.competitionId=originalDivision
    do ##class(Rugby.Service.Store).Put("Club",own),##class(Rugby.Service.Store).EndRequest()
    set foreign.day=day,foreign.date="2026-09-10",foreign.aiLastDay=day,foreign.backgroundTrainingDay=day,foreign.aiManagementMonth="2026-09"
    do ##class(Rugby.Service.Store).Put("Club",foreign)
    do ..Assert(('##class(Rugby.Service.LeagueDetail).Due(foreign,day+14))&&##class(Rugby.Service.LeagueDetail).Due(foreign,day+25),"Management decisions are due once per calendar month")
    set plan=##class(Rugby.Service.Rivals).Plan(foreign,day),again=##class(Rugby.Service.Rivals).Plan(foreign,day+14)
    do ..Assert(plan.version=again.version,"The monthly training plan survives different weeks")
    set next=##class(Rugby.Service.Rivals).Plan(foreign,day+25)
    do ..Assert((next.version>plan.version)&&(next.aiManagementMonth="2026-10"),"A new month renews the plan")
    set rows=##class(Rugby.Service.Store).All("Player","clubId",foreign.id),p=rows.%Get(0),pid=p.id,before=p.version
    set report=##class(Rugby.Service.BackgroundLeagues).Train(foreign.id,day+6),p=##class(Rugby.Service.Store).Get("Player",pid)
    do ..Assert((report.days=6)&&(report.playersTrained=rows.%Size())&&(p.version=before+1)&&(p.trainingLastProcessedDay=day+6),"Batch development writes each player only once for six daily sessions")
    set again=##class(Rugby.Service.BackgroundLeagues).Train(foreign.id,day+6)
    do ..Assert((again.playersTrained=0)&&(##class(Rugby.Service.Store).Get("Player",pid).version=p.version),"Repeated background catch-up never trains twice")
    do ..Assert('$isobject(##class(Rugby.Service.Store).Get("TrainingExecution",foreign.id_"-day"_(day+6),0)),"Background training creates no daily execution details")
    set stored=##class(Rugby.Service.Store).ParticipantFixtures("c1",2026),found=0
    for i=0:1:stored.%Size()-1 { if stored.%Get(i).id=f.id set found=1 }
    do ..Assert(found,"Season-filtered participant queries retain friendlies")
    set p=##class(Rugby.Service.Store).Get("Player",pid),p.clubId="",p.transferListed=0
    do ##class(Rugby.Service.Store).Put("Player",p)
    set pool=##class(Rugby.Service.Store).All("Player","marketRelevant",1),found=0
    for i=0:1:pool.%Size()-1 { if pool.%Get(i).id=pid set found=1 }
    do ..Assert(found,"Indexed market includes active free players from any league")
    set p.retired=1
    do ##class(Rugby.Service.Store).Put("Player",p)
    set pool=##class(Rugby.Service.Store).All("Player","marketRelevant",1),found=0
    for i=0:1:pool.%Size()-1 { if pool.%Get(i).id=pid set found=1 }
    do ..Assert('found,"Retired players leave the indexed market immediately")
    do ..Matches()
}
ClassMethod Matches()
{
    set own=##class(Rugby.Service.Store).Get("Club","c1"),clubs=##class(Rugby.Service.Store).All("Club"),pairs={}
    for i=0:1:clubs.%Size()-1 {
        set c=clubs.%Get(i)
        if c.id=own.id continue
        if 'pairs.%IsDefined(c.competitionId) do pairs.%Set(c.competitionId,[])
        do pairs.%Get(c.competitionId).%Push(c.id)
    }
    set it=pairs.%GetIterator()
    while it.%GetNext(.division,.ids) {
        set day=##class(Rugby.Service.SeasonCalendar).Day("2026-10-15"),f={"id":("background-simulation-"_division),"clubId":"c1","homeId":(ids.%Get(0)),"awayId":(ids.%Get(1)),"date":"2026-10-15","day":(day),"divisionId":(+division),"stage":"friendly","status":"scheduled","matchId":"","seed":593}
        for cid=f.homeId,f.awayId {
            set c=##class(Rugby.Service.Store).Get("Club",cid),c.day=day-3,c.date=##class(Rugby.Service.Injuries).Date(day-3),c.aiLastDay=day-3,c.backgroundTrainingDay=day-3
            do ##class(Rugby.Service.Store).Put("Club",c)
        }
        do ##class(Rugby.Service.Store).Put("Fixture",f),##class(Rugby.Service.Competition).Simulate(f)
        set saved=##class(Rugby.Service.Store).Get("Fixture",f.id)
        if division=own.competitionId {
            do ..Assert((saved.simulationDetail="full")&&(saved.simulationSteps=240),"Own division preserves the full aggregate match timeline")
        } else {
            do ..Assert((saved.simulationDetail="background")&&(saved.simulationSteps<50)&&('saved.%IsDefined("disciplineParticipants")),"Other divisions use a compact match timeline without retaining internal snapshots")
        }
        do ##class(Rugby.Test.MatchStatistics).CheckScorers(saved)
        set stats=##class(Rugby.Service.Store).All("PlayerMatchStats","clubId",f.homeId),found=0
        for i=0:1:stats.%Size()-1 { if stats.%Get(i).fixtureId=f.id set found=found+1 }
        do ..Assert((found>=15)&&saved.aiSettled,"Every division retains player statistics and settles the fixture")
        set again=##class(Rugby.Service.Store).Get("Club",f.homeId).balance
        do ##class(Rugby.Service.Rivals).SettleFixture(saved)
        do ..Assert(again=##class(Rugby.Service.Store).Get("Club",f.homeId).balance,"Repeated match settlement cannot duplicate income")
    }
}
ClassMethod Management()
{
    set own=##class(Rugby.Service.Store).Get("Club","c1"),day=own.day+1,r=##class(Rugby.Service.Rivals).Day(day),clubs=##class(Rugby.Service.Store).All("Club"),count=0
    for i=0:1:clubs.%Size()-1 { set c=clubs.%Get(i) if (c.id'=own.id)&&(c.competitionId=own.competitionId) set count=count+1 }
    do ..Assert(r.clubs.%Size()=clubs.%Size()-1,"The first monthly review covers all automatic clubs")
    set again=##class(Rugby.Service.Rivals).Day(day+1),reviews=0
    for i=0:1:again.clubs.%Size()-1 { if again.clubs.%Get(i).managementReview set reviews=reviews+1 }
    do ..Assert((again.clubs.%Size()=count)&&(reviews=0)&&(again.transferCompetition.decisions.%Size()=0),"A quiet day processes only the managed division and never repeats recruitment decisions")
    set clubs=##class(Rugby.Service.Store).All("Club")
    for i=0:1:clubs.%Size()-1 { set c=clubs.%Get(i) if c.id'=own.id do ..Assert(c.day=day+1,"Background clubs keep the current date without daily roster work") }
}

ClassMethod Benchmark()
{
    set f={"id":"background-benchmark","homeId":"c2","awayId":"c3","date":"2026-10-15","seed":593}
    for mode="full","background" {
        set started=$piece($ztimestamp,",",2),steps=0
        for repeat=1:1:20 {
            set f.simulationDetail=mode,rng={"rng":593},factors=##class(Rugby.Simulation.Discipline).Aggregate(f,rng),steps=steps+f.simulationSteps
        }
        write "BENCHMARK ",mode,": ",($piece($ztimestamp,",",2)-started)," seconds, ",steps," steps for 20 matches",!
    }
}

}

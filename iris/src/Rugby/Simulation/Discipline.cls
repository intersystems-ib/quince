Class Rugby.Simulation.Discipline Extends %RegisteredObject
{
Parameter VERSION = "1.0.0";
ClassMethod Count(players As %DynamicArray) As %Integer
{
    set count=0
    for i=0:1:players.%Size()-1 { if players.%Get(i).status="field" set count=count+1 }
    quit count
}
ClassMethod Event(m As %DynamicObject, type As %String, side As %String, p As %DynamicObject, text As %String)
{
    if m.%Get("aggregate",0) {
        do m.disciplineEvents.%Push({"type":(type),"side":(side),"playerId":(p.playerId),"clock":(m.clock),"text":(text)})
    } else {
        do ##class(Rugby.Simulation.Engine).Event(m,type,side,text,0,m.x,m.y,p.playerId)
    }
}
ClassMethod Card(m As %DynamicObject, side As %String, pid As %String, color As %String) As %Boolean
{
    if (m.status="finished")||('$listfind($listbuild("yellow","red"),color)) quit 0
    set players=m.%Get(side_"Players"),p=""
    for i=0:1:players.%Size()-1 { set candidate=players.%Get(i) if candidate.playerId=pid set p=candidate }
    if '$isobject(p) quit 0
    if p.status'="field" quit 0
    set stats=m.%Get(side_"Stats"),second=0,m.disciplineVersion=..#VERSION,m.redCardRule="permanent"
    if 'p.%IsDefined("cards") set p.cards=[]
    if color="yellow" {
        set p.yellowCards=p.%Get("yellowCards",0)+1,stats.yellowCards=stats.%Get("yellowCards",0)+1,second=p.yellowCards>=2
        do p.cards.%Push({"color":"yellow","clock":(m.clock)})
        if 'second {
            set p.status="sinBin",p.sinBinUntil=m.clock+600
            if m.%IsDefined("lightBoundaries") do m.lightBoundaries.%Set((p.sinBinUntil+19)\20,1)
        }
        do ..Event(m,"yellowCard",side,p,"Tarjeta amarilla para "_p.name_$select(second:". Segunda amarilla en el encuentro.",1:". Exclusión temporal de diez minutos de juego."))
    }
    if (color="red")||second {
        set p.status="sentOff",p.sinBinUntil=0,p.redCards=1,p.redCardReason=$select(second:"secondYellow",1:"dangerousPlay"),stats.redCards=stats.%Get("redCards",0)+1
        do p.cards.%Push({"color":"red","clock":(m.clock),"reason":(p.redCardReason)})
        do ..Event(m,"redCard",side,p,"Tarjeta roja para "_p.name_$select(second:" por doble amarilla.",1:" por juego intencionado y altamente peligroso.")_" Expulsión definitiva, sin sustitución.")
    }
    quit 1
}
ClassMethod Returns(m As %DynamicObject)
{
    if m.status="finished" quit
    for side="home","away" {
        set players=m.%Get(side_"Players")
        for i=0:1:players.%Size()-1 {
            set p=players.%Get(i)
            if (p.status="sinBin")&&(m.clock>=p.%Get("sinBinUntil",999999)) {
                set p.status="field",p.sinBinUntil=0
                do ..Event(m,"sinBinReturn",side,p,p.name_" vuelve al campo tras cumplir los diez minutos de exclusión.")
            }
        }
    }
}
ClassMethod Foul(m As %DynamicObject, side As %String, participants As %DynamicArray = "")
{
    set players=$select($isobject(participants):participants,1:m.%Get(side_"Players")),total=0,stats=m.%Get(side_"Stats")
    for i=0:1:players.%Size()-1 { set p=players.%Get(i) if p.status="field" set total=total+101-p.attributes.discipline }
    if total<=0 quit
    set target=##class(Rugby.Simulation.Engine).Random(m)*total,p=""
    for i=0:1:players.%Size()-1 {
        set q=players.%Get(i)
        if q.status'="field" continue
        set target=target-(101-q.attributes.discipline)
        if target<0 { set p=q quit }
    }
    if '$isobject(p) quit
    set stats.infringements=stats.%Get("infringements",0)+1,p.infringements=p.%Get("infringements",0)+1,r=##class(Rugby.Simulation.Engine).Random(m)
    set red=.008+((100-p.attributes.discipline)/25000),yellow=.10+((100-p.attributes.discipline)/1200)+$select(p.infringements>=3:.08,1:0)
    if r<red { set applied=..Card(m,side,p.playerId,"red") }
    elseif r<(red+yellow) { set applied=..Card(m,side,p.playerId,"yellow") }
}
ClassMethod Aggregate(f As %DynamicObject, rng As %DynamicObject) As %DynamicObject
{
    set m={"clock":0,"period":1,"homeScore":0,"awayScore":0,"status":"first","fixtureId":(f.id),"date":(f.%Get("date")),"rng":(rng.rng),"aggregate":true,"disciplineEvents":[],"injuryEvents":[],"homeSubs":0,"awaySubs":0,"homeStats":{},"awayStats":{}},seconds={"home":0,"away":0},powerSeconds={"home":0,"away":0},baseline={"home":0,"away":0},participants=[],injuries=[]
    for side="home","away" {
        set l=##class(Rugby.Service.Store).Get("Lineup",f.%Get(side_"Id")_"-default"),players=[]
        for i=0:1:14+l.bench.%Size() {
            set starter=i<15,pid=$select(starter:l.slots.%Get(i).playerId,1:l.bench.%Get(i-15)),p=##class(Rugby.Service.Store).Get("Player",pid)
            set s={"playerId":(p.id),"name":(p.name),"status":($select(starter:"field",1:"bench")),"attributes":(p.attributes),"playedSeconds":0,"position":($select(starter:i+1,1:p.position)),"naturalPosition":(p.position),"secondary":(p.secondary),"energy":(p.energy),"age":(p.age),"morale":(p.morale)}
            do ##class(Rugby.Simulation.Performance).ApplyMorale(s),players.%Push(s)
        }
        do m.%Set(side_"Players",players),m.%Set(side_"Tactic",f.%Get(side_"Tactic",{"tempo":"normal","defense":"normal"}))
        for i=0:1:players.%Size()-1 {
            set p=players.%Get(i),abilities(side,i)=##class(Rugby.Service.Development).Average(p)
            if i<15 do baseline.%Set(side,baseline.%Get(side)+(abilities(side,i)*(.65+(.35*p.energy/100))*(.9+(.1*p.morale/100))))
        }
    }
    set plans=f.%Get("tacticalAssessments",{}),m.aiTacticalAssessments={}
    for side="home","away" {
        set plan=plans.%Get(side),other=$select(side="home":"away",1:"home")
        if '$isobject(plan) set plan=##class(Rugby.Simulation.Tactics).Decide(m.%Get(side_"Players"),m.%Get(other_"Players"))
        do plans.%Set(side,plan),m.aiTacticalAssessments.%Set(side,plan)
    }
    set light=f.%Get("simulationDetail")="background",previousStep=0,steps=0
    if light {
        set m.lightBoundaries={}
        for step=1:1:240 { if (step=1)||(step=120)||(step=121)||(step=230)||(step=240)||((step#40)=20)||((step#60)=30) do m.lightBoundaries.%Set(step,1) }
    }
    for step=1:1:240 {
        if light { if 'm.lightBoundaries.%IsDefined(step) continue }
        set elapsed=(step-previousStep)*20,m.clock=previousStep*20,previousStep=step,steps=steps+1
        for side="home","away" { set changes=##class(Rugby.Simulation.Substitutions).Plan(m,side) do ##class(Rugby.Simulation.Substitutions).Apply(m,side,changes) }
        set m.clock=step*20,window=(step=1)||(step=121)||(step=230)||((step#40)=20)||((step#60)=30)
        if window set currentPower={},energies={},counts={}
        for side="home","away" {
            set players=m.%Get(side_"Players"),count=0,total=0,energy=0
            for i=0:1:players.%Size()-1 {
                set p=players.%Get(i)
                if p.status="field" set p.playedSeconds=p.playedSeconds+elapsed,count=count+1,energy=energy+p.energy,total=total+(abilities(side,i)*(.65+(.35*p.energy/100))*(.9+(.1*p.morale/100)))
            }
            do seconds.%Set(side,seconds.%Get(side)+(elapsed*count)),powerSeconds.%Set(side,powerSeconds.%Get(side)+(elapsed*total))
            if window do currentPower.%Set(side,total),energies.%Set(side,energy),counts.%Set(side,count)
            for interval=1:1:(elapsed\20) { if ##class(Rugby.Simulation.Engine).Random(m)<.055 do ..Foul(m,side) }
        }
        if window {
            for side="home","away" {
                set other=$select(side="home":"away",1:"home"),count=counts.%Get(side),energy=$select(count:energies.%Get(side)/count,1:0)
                set decision=##class(Rugby.Simulation.Tactics).Context(plans.%Get(side),energy,m.clock,m.%Get(side_"Score")-m.%Get(other_"Score"))
                do m.%Set(side_"Tactic",decision.tactic),m.aiTacticalAssessments.%Set(side,decision)
            }
            do ##class(Rugby.Simulation.AggregateScoring).Step(m,step,currentPower)
        }
        do ##class(Rugby.Simulation.Performance).Fatigue(m,elapsed)
        do ##class(Rugby.Service.Injuries).MatchTick(m,elapsed)
        for side="home","away" { do ##class(Rugby.Service.Injuries).Replace(m,side) }
        do ..Returns(m)
        if step=120 {
            set m.period=2,m.status="second"
            for side="home","away" { set team=m.%Get(side_"Players") for i=0:1:team.%Size()-1 { set p=team.%Get(i) if p.status="field" set p.energy=##class(Rugby.Simulation.Engine).Clamp(p.energy+7,0,100) } }
        }
    }
    set f.simulationSteps=steps
    set f.tacticalAssessments=m.aiTacticalAssessments,f.tacticalVersion=##class(Rugby.Simulation.Tactics).#VERSION
    for side="home","away" {
        do f.%Set(side_"Tactic",m.%Get(side_"Tactic"))
        for key="Score","Tries","Conversions","PenaltyGoals","PenaltyAttempts" { do f.%Set(side_key,m.%Get(side_key,0)) }
        do f.%Set(side_"YellowCards",m.%Get(side_"Stats").%Get("yellowCards",0)),f.%Set(side_"RedCards",m.%Get(side_"Stats").%Get("redCards",0))
        set players=m.%Get(side_"Players")
        for i=0:1:players.%Size()-1 {
            set p=players.%Get(i)
            if (i<15)||(p.playedSeconds>0) do participants.%Push({"side":(side),"playerId":(p.playerId),"playedSeconds":(p.playedSeconds),"morale":(p.morale),"positionMoralePenalty":(p.%Get("positionMoralePenalty",0)),"positionMoraleApplied":(p.%Get("positionMoraleApplied",0)),"energy":(p.energy)})
            if $isobject(p.%Get("injury")) do injuries.%Push({"playerId":(p.playerId),"injury":(p.injury)})
        }
    }
    set rng.rng=m.rng,f.disciplineVersion=..#VERSION,f.redCardRule="permanent",f.disciplineEvents=m.disciplineEvents,f.disciplineParticipants=participants,f.injuryEvents=m.injuryEvents,f.matchInjuries=injuries
    set f.statisticsPlayers={"home":(m.homePlayers),"away":(m.awayPlayers)},f.playerEnergyVersion=##class(Rugby.Simulation.Substitutions).#VERSION
    quit {"home":(seconds.home/72000),"away":(seconds.away/72000),"homeStrength":($select(baseline.home>0:powerSeconds.home/(baseline.home*4800),1:0)),"awayStrength":($select(baseline.away>0:powerSeconds.away/(baseline.away*4800),1:0))}
}
}

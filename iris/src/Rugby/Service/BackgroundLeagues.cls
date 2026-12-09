Class Rugby.Service.BackgroundLeagues Extends %RegisteredObject
{
Parameter VERSION = "1.0.0";
ClassMethod Train(club As %String, day As %Integer) As %DynamicObject
{
    set c=##class(Rugby.Service.Store).Get("Club",club),last=c.%Get("backgroundTrainingDay",c.%Get("aiLastDay",c.day)),report={"mode":"background","fromDay":(last+1),"throughDay":(day),"playersTrained":0,"days":0}
    if day<=last quit report
    set plan=##class(Rugby.Service.Rivals).Plan(c,day),context=##class(Rugby.Service.WeeklyTraining).Context(club,plan),qualities=##class(Rugby.Service.Staff).Qualities(club),players=##class(Rugby.Service.Store).All("Player","clubId",club),start=last+1
    if c.%Get("seasonStartDate")'="" { set opening=##class(Rugby.Service.SeasonCalendar).Day(c.seasonStartDate) if start<opening set start=opening }
    for i=0:1:players.%Size()-1 {
        set p=players.%Get(i),from=start,changed=0
        if p.%Get("trainingLastProcessedDay",from-1)>=from set from=p.trainingLastProcessedDay+1
        if p.%Get("signedDay",from)>from set from=p.signedDay
        for d=from:1:day {
            set date=##class(Rugby.Service.Injuries).Date(d)
            if ##class(Rugby.Service.SeasonCalendar).Summer(date) continue
            set group=##class(Rugby.Service.WeeklyTraining).Group(p,d,context),reserved=##class(Rugby.Service.SeasonCalendar).Reserved(date)
            if reserved set group=""
            set eligible=p.available&&(p.energy>=25),applied=##class(Rugby.Service.Development).Apply(p,group,d,qualities,0),morale=##class(Rugby.Service.Morale).Daily(p,d,(applied.focus="recovery")&&('reserved))
            if eligible&&$isobject(group)&&(group.focus'="recovery") set injury=##class(Rugby.Service.Injuries).Training(p,d,##class(Rugby.Service.Development).Intensity(group.intensity),qualities.%Get($select(p.category="academy":"academy",1:"fitness"),25))
            set p.trainingLastProcessedDay=d,changed=1
        }
        if changed { do ##class(Rugby.Service.Store).Put("Player",p) set report.playersTrained=report.playersTrained+1 }
    }
    set c.backgroundTrainingDay=day,c.backgroundVersion=..#VERSION,report.days=$select(day>=start:day-start+1,1:0)
    if day>c.day set c.day=day,c.date=##class(Rugby.Service.Injuries).Date(day)
    do ##class(Rugby.Service.Store).Put("Club",c)
    quit report
}
}

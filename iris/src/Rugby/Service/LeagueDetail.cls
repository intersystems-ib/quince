Class Rugby.Service.LeagueDetail Extends %RegisteredObject
{
ClassMethod Context(day As %Integer) As %DynamicObject
{
    set own=##class(Rugby.Service.Store).Get("Club",##class(Rugby.Service.Store).ManagedClub()),game=##class(Rugby.Service.Store).Game(),key=own.id_"|"_own.competitionId_"|"_day
    if $get(%RugbyCacheDepth)&&$isobject($get(%RugbyCache(game,"leagueDetail",key))) quit %RugbyCache(game,"leagueDetail",key)
    set result={"divisionId":(own.competitionId),"opponents":{}}
    for d=day:1:day+2 {
        set fixtures=##class(Rugby.Service.Store).All("Fixture","day",d)
        for i=0:1:fixtures.%Size()-1 {
            set f=fixtures.%Get(i)
            if f.%Get("archived",0)||(f.status="cancelled") continue
            if f.homeId=own.id do result.opponents.%Set(f.awayId,1)
            if f.awayId=own.id do result.opponents.%Set(f.homeId,1)
        }
    }
    if $get(%RugbyCacheDepth) set %RugbyCache(game,"leagueDetail",key)=result
    quit result
}
ClassMethod Detailed(c As %DynamicObject, day As %Integer) As %Boolean
{
    set scope=..Context(day)
    quit (c.competitionId=scope.divisionId)||scope.opponents.%IsDefined(c.id)
}
ClassMethod Due(c As %DynamicObject, day As %Integer) As %Boolean
{
    set month=$extract(##class(Rugby.Service.Injuries).Date(day),1,7)
    quit c.%Get("aiManagementMonth")'=month
}
ClassMethod FinanceDue(day As %Integer) As %Boolean
{
    set date=##class(Rugby.Service.Injuries).Date(day),dom=+$piece(date,"-",3),month=+$piece(date,"-",2)
    quit (dom=1)||(dom=21)||(dom=##class(Rugby.Service.MonthlyPayroll).Days(date))||((month=9)&&$listfind($listbuild(7,14,28),dom))
}
}

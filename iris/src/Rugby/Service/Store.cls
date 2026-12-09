Class Rugby.Service.Store Extends %RegisteredObject
{
ClassMethod Game() As %String { quit $get(%RugbyGame,"template") }
ClassMethod ManagedClub() As %String { quit $get(%RugbyManagedClub,"c1") }
ClassMethod LockName(global As %Boolean = 0) As %String
{
    quit $select(global||( ..Game()="template"):$name(^RugbyWrite),1:$name(^RugbyWrite(..Game())))
}
ClassMethod BeginRequest()
{
    if '$get(%RugbyCacheDepth) kill %RugbyCache
    set %RugbyCacheDepth=$get(%RugbyCacheDepth)+1
}
ClassMethod EndRequest()
{
    set %RugbyCacheDepth=$get(%RugbyCacheDepth)-1
    if %RugbyCacheDepth<=0 kill %RugbyCache,%RugbyCacheDepth
}
ClassMethod Get(kind As %String, id As %String, required As %Boolean = 1) As %DynamicObject
{
    set cached=$get(%RugbyCacheDepth)&&$data(%RugbyCache(..Game(),"get",kind,"@"_id))
    if cached { set payload=%RugbyCache(..Game(),"get",kind,"@"_id) }
    else {
        set o=$classmethod("Rugby.Model."_kind,"%OpenId",..Game()_"|"_id),payload=$select($isobject(o):o.Payload,1:"")
        if $get(%RugbyCacheDepth) set %RugbyCache(..Game(),"get",kind,"@"_id)=payload
    }
    if payload="" {
        if required do ..Fail(404,"NOT_FOUND","No se encuentra "_kind_" "_id)
        quit ""
    }
    set d=##class(%DynamicObject).%FromJSON(payload)
    do ..Flags(d),..Venue(kind,d)
    quit d
}
ClassMethod Venue(kind As %String, d As %DynamicObject)
{
    if '$listfind($listbuild("Fixture","Match"),kind) quit
    if $isobject(d.%Get("venue")) { if d.venue.%Get("name")'="" quit }
    set home=..Get("Club",d.%Get("homeId"),0)
    if $isobject(home)&&$isobject(home.%Get("stadium")) set d.venue=home.stadium
}
ClassMethod Put(kind As %String, d As %DynamicObject)
{
    do ..Venue(kind,d)
    set original=d
    if kind="RivalExecution" set d=##class(Rugby.Service.StorageMaintenance).Rivals(d)
    if kind="TrainingExecution" set d=##class(Rugby.Service.StorageMaintenance).Training(d)
    set previousSalary=""
    if (kind="Player")||(kind="Coach") set previousSalary=..Get(kind,d.id,0)
    if (kind="Player")&&('$isobject(previousSalary))&&(##class(Rugby.Service.TalentScale).Factor()<1) do ##class(Rugby.Service.TalentScale).Player(d)
    do ##class(Rugby.Service.MonthlyPayroll).Sync(kind,d,previousSalary)
    if kind="Player" do ##class(Rugby.Service.Seasons).Prepare(d)
    if kind="Player" set d.average=##class(Rugby.Service.Development).Average(d),d.form=d.average
    do ..Flags(d)
    set o=$classmethod("Rugby.Model."_kind,"%OpenId",..Game()_"|"_d.id)
    if '$isobject(o) set o=$classmethod("Rugby.Model."_kind,"%New") set o.Key=..Game()_"|"_d.id
    set d.version=o.Version+1,o.Version=d.version
    set o.Club=..Game()_"|"_d.%Get("clubId"),o.Match=..Game()_"|"_d.%Get("matchId"),o.Sequence=d.%Get("sequence",0)
    set o.Payload=d.%ToJSON()
    set sc=o.%Save()
    if $SYSTEM.Status.IsError(sc) throw ##class(%Exception.StatusException).CreateFromStatus(sc)
    if kind="PlayerMatchStats" do ##class(Rugby.Service.CompetitionStatistics).Project(o.Key,d)
    if $get(%RugbyCacheDepth) { set %RugbyCache(..Game(),"get",kind,"@"_d.id)=o.Payload kill %RugbyCache(..Game(),"all",kind) }
    set ^RugbyWorld(##class(Rugby.Service.Store).Game(),"catalog",kind,d.id)=1
    set previous={}
    if o.Version>1 { set previousJSON=$get(^RugbyWorld(..Game(),"indexed",kind,d.id),"{}"),previous=##class(%DynamicObject).%FromJSON(previousJSON) }
    set indexed={}
    for field="clubId","matchId","competitionId","competitionKey","source","playerId","homeId","awayId","day","status","marketRelevant","fixtureSeason" {
        if previous.%IsDefined(field) kill ^RugbyWorld(..Game(),"lookup",kind,field,"@"_previous.%Get(field),d.id)
        if ..LookupDefined(kind,d,field) { set value=..LookupValue(kind,d,field) do indexed.%Set(field,value) set ^RugbyWorld(..Game(),"lookup",kind,field,"@"_value,d.id)=1 }
    }
    set ^RugbyWorld(..Game(),"indexed",kind,d.id)=indexed.%ToJSON()
    if kind="Fixture" {
        set oldDay=$get(^RugbyWorld(..Game(),"fixtureDayOf",d.id),"")
        if oldDay'="" kill ^RugbyWorld(..Game(),"fixtureDays",oldDay,d.id)
        set ^RugbyWorld(..Game(),"fixtureDays",d.day,d.id)=1,^RugbyWorld(..Game(),"fixtureDayOf",d.id)=d.day
        set revision=$increment(^RugbyWorld(..Game(),"resultsRevision"))
        kill ^RugbyWorld(..Game(),"recentResultsCache")
        if $get(%RugbyCacheDepth)&&((d.homeId=..ManagedClub())||(d.awayId=..ManagedClub())) kill %RugbyCache(..Game(),"leagueDetail")
    }
    if kind="TrainingExecution" { set original.version=d.version do ##class(Rugby.Service.AttributeProgress).Record(original) }
    if (kind="Player")&&$isobject(previousSalary) {
        if ('previousSalary.%Get("available",1))&&d.available&&(previousSalary.clubId=d.clubId) do ##class(Rugby.Service.Management).ReturnToBench(d)
    }
}
ClassMethod Flags(d As %DynamicObject)
{
    for field="available","settled","generatedRoster","realIdentity","transferListed" {
        if d.%IsDefined(field) do d.%Set(field,+d.%Get(field),"boolean")
    }
}
ClassMethod LookupDefined(kind As %String, d As %DynamicObject, field As %String) As %Boolean
{
    if field="marketRelevant" quit kind="Player"
    if field="fixtureSeason" quit kind="Fixture"
    quit d.%IsDefined(field)
}
ClassMethod LookupValue(kind As %String, d As %DynamicObject, field As %String) As %String
{
    if field="marketRelevant" quit ('d.%Get("rosterArchived",0))&&('d.%Get("transferMarketRemoved",0))&&('d.%Get("retired",0))&&('d.%Get("retirementAnnounced",0))&&(d.%Get("contractStatus")'="retired")&&((d.clubId="")||d.%Get("transferListed",0))
    if field="fixtureSeason" quit ##class(Rugby.Service.Competition).Year(d.%Get("date",##class(Rugby.Service.Injuries).Date(d.day)))
    quit d.%Get(field)
}
ClassMethod All(kind As %String, field As %String = "", value As %String = "") As %DynamicArray
{
    if $get(%RugbyCacheDepth)&&$data(%RugbyCache(..Game(),"all",kind,"@"_field,"@"_value)) {
        set ids=##class(%DynamicArray).%FromJSON(%RugbyCache(..Game(),"all",kind,"@"_field,"@"_value)),a=[]
        for i=0:1:ids.%Size()-1 { do a.%Push(..Get(kind,ids.%Get(i))) }
        quit a
    }
    if $listfind($listbuild("clubId","matchId","competitionId","competitionKey","source","playerId","homeId","awayId","day","status","marketRelevant","fixtureSeason"),field) {
        if '$get(^RugbyWorld(..Game(),"lookupReady",kind,field)) {
            kill ^RugbyWorld(..Game(),"lookup",kind,field)
            set id=""
            for { set id=$order(^RugbyWorld(..Game(),"catalog",kind,id)) quit:id=""  set item=..Get(kind,id) if ..LookupDefined(kind,item,field) { set indexedValue=..LookupValue(kind,item,field),^RugbyWorld(..Game(),"lookup",kind,field,"@"_indexedValue,id)=1 set idx=##class(%DynamicObject).%FromJSON($get(^RugbyWorld(..Game(),"indexed",kind,id),"{}")) do idx.%Set(field,indexedValue) set ^RugbyWorld(..Game(),"indexed",kind,id)=idx.%ToJSON() } }
            set ^RugbyWorld(..Game(),"lookupReady",kind,field)=1
        }
        set a=[],id=""
        for { set id=$order(^RugbyWorld(..Game(),"lookup",kind,field,"@"_value,id)) quit:id=""  do a.%Push(..Get(kind,id)) }
        do ..RememberAll(kind,field,value,a)
        quit a
    }
    set a=[],id=""
    for { set id=$order(^RugbyWorld(##class(Rugby.Service.Store).Game(),"catalog",kind,id)) quit:id=""  set d=..Get(kind,id) if (field="")||(d.%Get(field)=value) do a.%Push(d) }
    do ..RememberAll(kind,field,value,a)
    quit a
}
ClassMethod RememberAll(kind As %String, field As %String, value As %String, a As %DynamicArray)
{
    if '$get(%RugbyCacheDepth) quit
    set ids=[]
    for i=0:1:a.%Size()-1 { do ids.%Push(a.%Get(i).id) }
    set %RugbyCache(..Game(),"all",kind,"@"_field,"@"_value)=ids.%ToJSON()
}
ClassMethod ParticipantFixtures(club As %String, year As %String = "") As %DynamicArray
{
    set result=[],seen={}
    if (year'="")&&('$get(^RugbyWorld(..Game(),"lookupReady","Fixture","fixtureSeason"))) set warm=..All("Fixture","fixtureSeason",year)
    for field="homeId","awayId" {
        if '$get(^RugbyWorld(..Game(),"lookupReady","Fixture",field)) set warm=..All("Fixture",field,club)
        set id=""
        for {
            set id=$order(^RugbyWorld(..Game(),"lookup","Fixture",field,"@"_club,id))
            quit:id=""
            if seen.%IsDefined(id) continue
            if (year'="")&&('$data(^RugbyWorld(..Game(),"lookup","Fixture","fixtureSeason","@"_year,id))) continue
            do result.%Push(..Get("Fixture",id)),seen.%Set(id,1)
        }
    }
    quit result
}
ClassMethod CurrentPlayers() As %DynamicArray
{
    set result=[],clubs=..All("Club")
    for i=0:1:clubs.%Size()-1 { set players=..All("Player","clubId",clubs.%Get(i).id) for j=0:1:players.%Size()-1 { do result.%Push(players.%Get(j)) } }
    set free=..All("Player","marketRelevant",1)
    for i=0:1:free.%Size()-1 { set p=free.%Get(i) if p.clubId="" do result.%Push(p) }
    quit result
}
ClassMethod EnsureFixtureDays()
{
    if $get(^RugbyWorld(..Game(),"fixtureDaysReady")) quit
    kill ^RugbyWorld(..Game(),"fixtureDays"),^RugbyWorld(..Game(),"fixtureDayOf")
    set all=..All("Fixture")
    for i=0:1:all.%Size()-1 { set f=all.%Get(i),^RugbyWorld(..Game(),"fixtureDays",f.day,f.id)=1,^RugbyWorld(..Game(),"fixtureDayOf",f.id)=f.day }
    set ^RugbyWorld(..Game(),"fixtureDaysReady")=1
}
ClassMethod Fail(status As %Integer, code As %String, message As %String)
{
    throw ##class(%Exception.General).%New(message,status,code)
}
ClassMethod CheckVersion(d As %DynamicObject, b As %DynamicObject)
{
    if b.%Get("version",-1)'=d.version do ..Fail(409,"VERSION_CONFLICT","Los datos han cambiado. Recarga antes de guardar.")
}
ClassMethod Key(key As %String)
{
    if (key="")||($length(key)>100)||($translate(key,"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.","")'="") do ..Fail(400,"IDEMPOTENCY_KEY","Se requiere Idempotency-Key de 1 a 100 caracteres alfanuméricos, guion o punto.")
}
ClassMethod Managed(id As %String)
{
    if id'=..ManagedClub() do ..Fail(403,"CLUB_FORBIDDEN","Solo puedes gestionar el club de esta partida.")
}
ClassMethod Active(club As %String) As %Boolean
{
    set a=..All("Match"),active=0
    for i=0:1:a.%Size()-1 { set m=a.%Get(i) if ((m.homeId=club)||(m.awayId=club))&&(m.status'="scheduled")&&(m.status'="finished") set active=1 }
    quit active
}
ClassMethod Integer(v, low As %Integer, high As %Integer) As %Boolean
{
    quit (v?1.N)&&(v>=low)&&(v<=high)
}
}

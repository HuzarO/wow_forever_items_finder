-- Hand-written fixture in the format of Data/Sources.lua (tools/build_sources.py).
local _, ns = ...
ns.SourceInfo = {classicdb="fixture",api="static-forever-eu",items=5}
ns.Professions = {[197]="Tailoring"}
ns.Instances = {[36]={n="The Deadmines",raid=false,m=0,x=-11208.7,y=1675.9},[2900]={n="Barrow Deeps",raid=true,e={1431,0.25,0.75}}}
ns.SourceNpcs = {}
do local T = ns.SourceNpcs
T[448]={n="Hogger",l={11,11},r=1,m=0,p={-9500,-900,-9600,-1000}}
T[11]={n="Merchant Mo",l={30,30},t="Cloth Vendor",m=0,p={-8800,601}}
T[12]={n="Quest Giver",l={30,30},m=1,p={100,200}}
T[639]={n="Edwin VanCleef",l={21,21},r=1,m=36}
end
ns.SourceObjects = {}
do local T = ns.SourceObjects
T[1618]={n="Silkweed",g="herb",m=0,p={-9000,500},m2=1,p2={100,200}}
end
ns.SourceQuests = {}
do local T = ns.SourceQuests
T[7]={n="Hood Quest",l=20,f="A",g={12}}
end
ns.SourceCrafts = {}
do local T = ns.SourceCrafts
T[502]={n="Sash Pattern",p=197,s=150,r={300,4,301,1},rc=200}
end
ns.SourceEncounters = {}
do local T = ns.SourceEncounters
T[50]={n="Barrow King",i="Barrow Deeps",m=2900,raid=1}
end
ns.SourceItemNames = {}
do local T = ns.SourceItemNames
T[200]="Pattern: Sash"
T[300]="Bolt of Silk"
T[301]="Silkweed"
end
ns.Sources = {}
do local S = ns.Sources
S[90001]={{"d",448,12.5},{"v",11,0},{"q",7,1}}
S[90002]={{"c",502}}
S[90003]={{"b",50,12.5,1}}
S[90004]={{"d",639,8}}
S[90005]={{"w",120,30,40}}
S[200]={{"d",448,1.5}}
S[301]={{"o",1618,100},{"sk",20,10,30},{"k",448,80},{"f","Elwynn Forest"},{"v",11,0}}
end

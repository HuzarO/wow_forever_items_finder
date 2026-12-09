-- Hand-written fixture in the format of Data/Recipes.lua (tools/build_sources.py --recipes-out).
local _, ns = ...
ns.RecipeInfo = {api="static-forever-eu",classicdb="fixture",count=5}
ns.RecipeTrainers = {[1]={11,12}}
ns.RecipeItemPrices = {[200]=1500}
ns.Recipes = {}
do local R = ns.Recipes
R[2963]={n="Bolt of Silk",p=197,c=300,r={301,2},s=1,st=1,ic={7,5}}
R[502]={n="Sash Pattern",p=197,c=90002,r={300,4,301,1},s=150,ri={200},ic={4,1}}
R[3001]={n="Silk Hood",p=197,c=90001,r={300,3},s=120,t=1,tc=12000,fo="Anvil",ic={4,1}}
R[-58900]={n="Fel Cape",p=197,c=279269,r={300,1},new=1,ic={4,1}}
R[7000]={n="Enchant Bracer - Minor Stamina",p=333,r={301,2},s=50,q={7}}
end

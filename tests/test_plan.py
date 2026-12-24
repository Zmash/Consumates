"""The list, stock, crafting and mail logic. Run: python tests/test_plan.py"""
import pathlib
from lupa.lua51 import LuaRuntime
A = pathlib.Path(__file__).resolve().parent.parent / "Consumates"
L = LuaRuntime(unpack_returned_tuples=True)
L.execute("ns = {}")
for f in ("Lists", "Data", "Plan"):
    L.execute("local s, n = ... ; assert(loadstring(s, n))('Consumates', ns)", (A / f"{f}.lua").read_text(encoding="utf-8"), f)
L.execute(r'''
P = { [274275]=319492,[274274]=403375,[274273]=339990,[274276]=390000,[13512]=348915,[13510]=338500,[13511]=354999,
  [13452]=7988,[9206]=10899,[12217]=3458,[250072]=2230,[8928]=800,[8985]=480,[12643]=849,[12404]=896,[13454]=18662,
  [9155]=7200,[250341]=18787,[250070]=966,[3824]=4464,[13444]=18200,[20520]=13700,[13457]=12472,[250335]=8194,[13446]=3110,
  [248822]=29994,[248823]=13000,[13463]=7499,[13465]=1306,[13466]=1990,[8838]=2215,[8846]=7340 }
price = function(id) return P[id] end
function list(spec, raid, profile, focus, off) return ns.BuildList({ spec=spec, raid=ns.Raids[raid], profile=profile or "Normal",
  focus=focus or "Damage", hours=4, price=price, off=off }) end
function flask(spec, raid, focus) return ns.PickFlask(spec, ns.Raids[raid], focus or "Damage", price) end
function rows(groups, kind, name) for _, g in ipairs(groups) do if g.kind == kind and g.name == name then
  local t = {} for _, r in ipairs(g.rows) do t[r.id] = r.n end return t end end return {} end
function sum(groups) local s = 0 for _, g in ipairs(groups) do for _, r in ipairs(g.rows) do s = s + (r.cost or 0) end end return s end
one = { { id=13452, need=6, key=13452, on=true } }
''')
E = L.eval
# flasks: most DPS, the cheaper one within noise, health in Safe, no Natural bonus for Onyxia
assert E("flask('ENHANCEMENT',1)") == 13512 and E("flask('ROGUE',1)") == 274275, "Precision beats Aggression on price"
assert E("flask('ENHANCEMENT',1,'Safe')") == 274273 and E("flask('ROGUE',1,'Safe')") == 274275
assert E("flask('ENHANCEMENT',3,'Safe')") == 13510 and E("flask('ROGUE',3,'Safe')") == 13510
assert E("flask('ROGUE',3)") == 13512 and E("flask('RESTORATION',1)") == 13511
assert E("ns.PickFlask('ROGUE', ns.Raids[1], 'Damage', price, {[13512]=40})") == 13512, "own sim values win"
X = "ns.PickFlask('ROGUE', ns.Raids[2], 'Damage', function(id) return ({[274273]=30,[274274]=10,[13512]=1})[id] end, {[274273]=8,[274274]=7,[13512]=4}, %s)"
assert E(X % "400") == 274274 and E(X % "100") == 274273 and E(X % "2000") == 13512, "close in DPS: the cheaper one"
# only one weapon oil or stone: the best value once simmed, the first the weapon takes before that
W = "(function(s, stones, p) for _, r in ipairs(ns.BuildList({ spec='ENHANCEMENT', raid=ns.Raids[1], profile='Normal', focus='Damage', hours=4, total=800, stones=stones, sim=s, price=function(id) return p and p[id] or P[id] end })) do if r.key == 'imbue' then return r.id end end end)(%s)"
SIMMED, AXE = "{[12404]=5.7,[3824]=4.1,[20750]=6.4,[18262]=10.8}", "{[12404]=1,[12643]=0}"
assert E(W % f"nil,{AXE}") == 12404 and E(W % "nil,{[12404]=0,[12643]=1}") == 12643 and E(W % f"{{[3824]=3.3}},{AXE}") == 12404, "values from before the change do not count"
assert E(W % f"{SIMMED},{AXE},{{[12404]=609,[3824]=3270,[20750]=3868,[18262]=23970}}") == 12404, "19 gold for five more DPS is too much"
assert E(W % f"{SIMMED},{AXE},{{[12404]=609,[3824]=3270,[20750]=3868,[18262]=3000}}") == 18262, "cheap enough"
# next to nothing for its gold: off, but a click brings it back
weak = lambda dps, price, off="{}": E(f"(function() for _, r in ipairs(ns.BuildList({{ spec='ENHANCEMENT', raid=ns.Raids[1], profile='Normal', focus='Damage', hours=3, total=800, off={off}, sim={{[12217]={dps}}}, price=function() return {price} end }})) do if r.id == 12217 then return r.on, r.off end end end)()")
assert weak(2.4, 3140) == (False, True) and weak(2.4, 3140, "{[12217]=false}") == (True, True), "3.8 gold for 2.4 DPS"
assert weak(2.4, 1000) == (True, False) and weak(9, 30000) == (True, False) and weak(2.4, "nil") == (True, False), "cheap, strong or without a price: stays"
# lists
assert E("list('ROGUE',1)[1].on") is True and E("list('ROGUE',1,'Cheap')[1].on") is False
assert E("list('ROGUE',1,'Cheap',nil,{flask=false})[1].on") is True, "the flask can be switched on in Cheap"
has = L.eval("function(l, id) for _, r in ipairs(l) do if r.id == id then return r.need end end end")
assert has(E("list('ROGUE',3)"), 13457) == 4 and has(E("list('ROGUE',1)"), 13457) is None
assert has(E("list('ROGUE',1,'Normal','Safe')"), 250335) == 4
assert L.eval("(function() local n = 0 for _, r in ipairs(list('ROGUE',1,'Normal','Safe')) do if r.id == 13446 then n = n + 1 end end return n end)()") == 1, "no item twice"
# own stock: bags, bank, bank character
L.execute('''chars = { Main = { bags={[13452]=1}, bank={[13452]=1}, mail={} }, Alt = { bags={[13452]=2}, bank={[13452]=1}, mail={} } }
g, o, s = ns.MakePlan({ rows=one, target="Main", viewer="Main", chars=chars, crafters={}, price=price })''')
assert dict(E("rows(g,'Bank')")) == {13452: 1} and dict(E("rows(g,'Char','Alt')")) == {13452: 3} and dict(E("rows(g,'Auction House')")) == {13452: 1}
assert chars_ok if (chars_ok := E("chars.Alt.bags[13452]") == 2) else False, "stock tables are not changed"
L.execute('g, o, s = ns.MakePlan({ rows=one, target="Main", viewer="Alt", chars=chars, crafters={}, price=price })')
assert dict(E("rows(g,'Mail','Main')")) == {13452: 2} and dict(E("rows(g,'Bank')")) == {13452: 1} and dict(E("rows(g,'Auction House')")) == {13452: 1}
L.execute('chars.Main.mail[13452] = 4; g = ns.MakePlan({ rows=one, target="Main", viewer="Alt", chars=chars, crafters={}, price=price })')
assert E("#g") == 0, "what is in the mail is not bought again"
# Demonic Runes are soulbound Dark Runes: the raider's own count, nobody else's
L.execute('''runes = { { id=20520, need=10, key=20520, on=true } }
chars = { Main = { bags={[12662]=8}, bank={}, mail={} }, Alt = { bags={[12662]=5}, bank={}, mail={} } }
g, o, s = ns.MakePlan({ rows=runes, target="Main", viewer="Main", chars=chars, crafters={}, price=price })''')
assert E("#g") == 1 and dict(E("rows(g,'Auction House')")) == {20520: 2} and E("s.missing[1].n") == 2 and E("ns.Have(chars.Main, 20520)") == 8
L.execute('''chars.Main.bank[12662] = 4; g, o, s = ns.MakePlan({ rows=runes, target="Main", viewer="Main", chars=chars, crafters={}, price=price })''')
assert E("#g") == 1 and dict(E("rows(g,'Bank')")) == {12662: 2} and E("s.stocked") == 1
# the campfire: off until ticked, then one of it, always made and never bought, whatever the hours
camp = lambda known: list(E("ns.CampFor({%s})" % ",".join("[%d]=true" % i for i in known)).values())
assert camp([279981, 279967, 279956, 13452]) == [279956, 279967] and camp([]) == [], "no fires"
L.execute('''P[279967] = 1 fire = ns.BuildList({ spec="ROGUE", raid=ns.Raids[1], profile="Cheap", focus="Damage", hours=8, price=price, camp={279967,279956} })
fire = { fire[#fire-1], fire[#fire] } offAtFirst = not fire[1].on and not fire[2].on fire[1].on, fire[2].on = true, true
chars = { Main = { bags={[279956]=1}, bank={}, mail={} } }
g, o, s = ns.MakePlan({ rows=fire, target="Main", viewer="Main", chars=chars, crafters={ Main={ own=true, items={[279967]=true,[279956]=true} } }, price=price })''')
assert dict(E("rows(g,'Campfire')")) == {279967: 1} and dict(E("rows(g,'Craft')")) == {}
assert dict(E("rows(g,'Auction House')")) == {6291: 1} and dict(E("rows(g,'Vendor')")) == {3371: 1}
assert E("offAtFirst") and E("#s.missing") == 0 and (E("s.stocked"), E("s.total")) == (1, 2), "no request to mates"
# crafting on an own character, seen from the bank character: buy the mats, mail them over
L.execute('''chars = { Main = { bags={[13465]=2}, bank={}, mail={} }, Alt = { bags={[13466]=5}, bank={}, mail={} } }
two = { { id=13452, need=3, key=13452, on=true } }
g = ns.MakePlan({ rows=two, target="Main", viewer="Alt", chars=chars, crafters={ Main={ own=true, items={[13452]=true} } }, price=price })''')
assert dict(E("rows(g,'Craft','Main')")) == {13452: 3} and dict(E("rows(g,'Mail','Main')")) == {13466: 5}
assert dict(E("rows(g,'Auction House')")) == {13465: 4, 13466: 1} and dict(E("rows(g,'Vendor')")) == {8925: 3}
# order from a friend
L.execute('''mate = { ["Brew Smith"] = { items = { [274275]=true, [13452]=true, [9206]=true } } }
r3 = { { id=274275, need=1, key="flask", on=true }, { id=13452, need=3, key=13452, on=true }, { id=9206, need=4, key=9206, on=true } }
empty = { Rogue = { bags={}, bank={}, mail={} } }
g, o, s = ns.MakePlan({ rows=r3, target="Rogue", viewer="Rogue", chars=empty, crafters=mate, price=price, minSaving=5000 })''')
assert round(E("o['Brew Smith'].saves")) == 60007 - 0 + 3 * 896 + 4 * 844 or E("o['Brew Smith'].saves") > 60000
assert E("rows(g,'Auction House')[248823]") == 12 and E("rows(g,'Vendor')[8925]") == 7
L.execute('g, o = ns.MakePlan({ rows=r3, target="Rogue", viewer="Rogue", chars=empty, crafters=mate, price=price, minSaving=1e6 })')
assert E("next(o)") is None and dict(E("rows(g,'Auction House')")) == {274275: 1, 13452: 3, 9206: 4}, "too little saved: buy"
L.execute('g, o = ns.MakePlan({ rows=r3, target="Rogue", viewer="Rogue", chars=empty, crafters=mate, price=price, sent={[274275]=1,[13452]=3,[9206]=4} })')
assert E("#g") == 0, "an order on its way is not planned twice"
# no price known, reserved mats
L.execute('g = ns.MakePlan({ rows={{id=20747,need=8,key=1,on=true}}, target="Rogue", viewer="Rogue", chars=empty, crafters={}, price=price })')
assert E("g[1].rows[1].unknown") is True
L.execute('''c = { Z = { bags={[13465]=6,[13466]=6}, bank={}, mail={} } }
g = ns.MakePlan({ rows=two, target="Z", viewer="Z", chars=c, crafters={Z={own=true,items={[13452]=true}}}, price=price, reserved={[13465]=6} })''')
assert dict(E("rows(g,'Auction House')")) == {13465: 6}, "a friend's mats are not used up"
# mail
name = L.eval("function(id) return ({[274275]='Flask of Natural Precision',[13452]='Elixir of the Mongoose'})[id] end")
text = L.globals().ns.MailText("C", "Rogue Mate", L.eval("{{id=274275,n=1},{id=13452,n=3}}"), "abc12", name)
assert text == "CRAFT for Rogue Mate\n1x Flask of Natural Precision\n3x Elixir of the Mongoose\n\nCM1:C:abc12:Rogue Mate:274275x1,13452x3", text
m = L.globals().ns.ParseMail(text)
assert (m.kind, m.who, m.id, m["items"][2].id, m["items"][2].n) == ("C", "Rogue Mate", "abc12", 13452, 3)
for bad in ("", "hi", "CM1:C:a:B:99999x1", "CM1:C:a:B:13452x0", "CM1:C:a:B:13452x101", "CM1:X:a:B:13452x1", "CM1:C:a:|cff:13452x1", None, 5):
    assert L.globals().ns.ParseMail(bad) is None, bad
# only complete crafts are ordered
L.execute("fit, need = ns.FitOrder({{id=13452,n=3},{id=9206,n=4}}, {[13465]=5,[13466]=9,[8925]=9,[8838]=9})")
assert E("#fit") == 1 and E("fit[1].n") == 2 and dict(E("need")) == {13465: 4, 13466: 4, 8925: 2}
# stacks
L.execute("st = ns.AttachSteps({[1]=25}, {{bag=0,slot=1,id=1,n=20},{bag=0,slot=2,id=1,n=20}}, 12)")
assert E("#st") == 2 and E("st[1].split") is None and E("st[2].n") == 5 and E("st[2].split") is True
assert L.eval("(select(2, ns.AttachSteps({[1]=50}, {{bag=0,slot=1,id=1,n=20}}, 12)))") == "missing"
assert L.eval("(select(2, ns.AttachSteps({[1]=2}, {{bag=0,slot=1,id=1,n=1},{bag=0,slot=2,id=1,n=1}}, 1)))") == "too many"
print("plan ok")

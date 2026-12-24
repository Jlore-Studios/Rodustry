--!strict
-- Rodustry: original file (GPL-3.0).
-- What processors of a player's base do on a server: watch, count, switch off and on, and send units (tools/flows/base).
export type Program = { about: string, parts: { string }, code: string }

local programs: { Program } = {
	{
		about = "turns generators off while the batteries are full",
		parts = { "battery", "power-node", "combustion-generator", "combustion-generator", "message" },
		code = [[
sensor stored battery1 @powerNetStored
sensor most battery1 @powerNetCapacity
sensor makes node1 @powerNetIn
sensor takes node1 @powerNetOut
op div share stored most
jump enough greaterThan share 0.9
jump end greaterThan share 0.5
set on 1
jump switch always 0 0
enough:
set on 0
switch:
control enabled generator1 on 0 0 0
control enabled generator2 on 0 0 0
print "batteries: "
op mul percent share 100
op floor percent percent 0
print percent
print "%\n"
op sub balance makes takes
print balance
printflush message1
]],
	},
	{
		about = "counts what the containers hold, item by item",
		parts = { "container", "container", "message", "memory-cell" },
		code = [[
set i 0
set all 0
kind:
lookup item what i
jump out strictEqual what null
set n 0
set sum 0
store:
getlink from n
sensor type from @type
jump next notEqual type @container
sensor held from what
op add sum sum held
next:
op add n n 1
jump store lessThan n @links
write sum cell1 i
op add all all sum
jump skip equal sum 0
print what
print ": "
print sum
print "\n"
skip:
op add i i 1
jump kind lessThan i 16
out:
print all
printflush message1
]],
	},
	{
		about = "lets a door of conveyors run by what is in stock",
		parts = { "container", "conveyor", "conveyor", "sorter" },
		code = [[
sensor copper container1 @copper
sensor lead container1 @lead
sensor room container1 @itemCapacity
op div share copper room
op lessThan open share 0.8
control enabled conveyor1 open 0 0 0
op div share lead room
op lessThan open share 0.8
control enabled conveyor2 open 0 0 0
jump less lessThan copper lead
control config sorter1 @lead 0 0 0
jump end always 0 0
less:
control config sorter1 @copper 0 0 0
]],
	},
	{
		about = "keeps pumps and tanks in order",
		parts = { "liquid-container", "mechanical-pump", "switch", "liquid-router" },
		code = [[
sensor water container1 @water
sensor most container1 @liquidCapacity
sensor on switch1 @enabled
op div full water most
op greaterThan low 0.3 full
op or run low on
control enabled pump1 run 0 0 0
sensor flow router1 @totalLiquids
op max peak peak flow
set last flow
op sub change flow last
op abs change change 0
jump end lessThan change 0.01
op add moves moves 1
]],
	},
	{
		about = "flies its units round",
		parts = { "memory-cell" },
		code = [[
ubind @poly
jump end equal @unit null
sensor ux @unit @x
sensor uy @unit @y
sensor flag @unit @flag
op add angle angle 2
op cos dx angle 0
op sin dy angle 0
op mul dx dx 6
op mul dy dy 6
op add tx dx @thisx
op add ty dy @thisy
ucontrol move tx ty 0 0 0
ucontrol within tx ty 6 near 0
write ux cell1 0
write uy cell1 1
op len far ux uy
op add trips trips near
]],
	},
}

return table.freeze(programs)

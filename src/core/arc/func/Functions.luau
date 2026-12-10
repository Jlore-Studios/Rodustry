--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's functional interfaces (arc-core/src/arc/func), each a Luau function type (CLAUDE.md, rule 3): a lambda that
-- upstream passes as a Cons is a Luau function, and its `get` is a call. None of them has a default or static
-- method, so there is nothing else to port, and port/status.json marks each replaced by this file. A float is a
-- number, an int is a number, and a long is two (hi, lo: src/core/java/Long.luau). ConsT may throw; a Luau function
-- errors instead. Code may write the function type inline or name it here: `Functions.Cons<Vec2>`.

export type Boolc = (b: boolean) -> ()
export type Boolf<T> = (t: T) -> boolean
export type Boolf2<A, B> = (a: A, b: B) -> boolean
export type Boolf3<P1, P2, P3> = (a: P1, b: P2, c: P3) -> boolean
export type Boolp = () -> boolean
export type Cons<T> = (t: T) -> ()
export type Cons2<T, N> = (t: T, n: N) -> ()
export type Cons3<P1, P2, P3> = (param1: P1, param2: P2, param3: P3) -> ()
export type Cons4<P1, P2, P3, P4> = (param1: P1, param2: P2, param3: P3, param4: P4) -> ()
export type ConsT<T> = (t: T) -> ()
export type FloatFloatf = (f: number) -> number
export type Floatc = (f: number) -> ()
export type Floatc2 = (x: number, y: number) -> ()
export type Floatc4 = (x: number, y: number, x2: number, y2: number) -> ()
export type Floatf<T> = (t: T) -> number
export type Floatp = () -> number
export type Func<P, R> = (param: P) -> R
export type Func2<P1, P2, R> = (param1: P1, param2: P2) -> R
export type Func3<P1, P2, P3, R> = (param1: P1, param2: P2, param3: P3) -> R
export type IntIntf = (value: number) -> number
export type Intc = (i: number) -> ()
export type Intc2 = (x: number, y: number) -> ()
export type Intc4 = (x: number, y: number, x2: number, y2: number) -> ()
export type Intf<T> = (t: T) -> number
export type Intp = () -> number
export type Longf<T> = (t: T) -> (number, number)
export type Prov<T> = () -> T

return table.freeze({})

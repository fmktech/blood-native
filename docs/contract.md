# Blood Lights: module contract (frozen)

Dependency direction: `lights` <- `bloodlights` <- `bloodhost`. Nothing points back.
`bloodhost` is a separate package because a package's exports are linked into its macOS test binary, where UIKit is missing.

## `lights/lights.blood` (namespace `lights`): pure rules, no UI, no host access

```blood
pub const SIDE: u64 = 5
pub const CELLS: u64 = 25
pub const SNAPSHOT_BYTES: u64 = 20

/// Bit `row * SIDE + col` is 1 when that cell is lit. Bits 25..31 are always 0.
@derive(Copy, Eq, Show) pub struct Board { priv bits: u32 }
pub fn Board.dark() -> Board                        // the solved board
pub fn Board.from_bits(bits: u32) -> Option<Board>  // .None when any bit above 24 is set
pub fn Board.raw(b: Board) -> u32
pub fn Board.lit(b: Board, cell: u64) -> bool       // false when cell >= CELLS
pub fn Board.press(mut b: Board, cell: u64)         // flips cell and orthogonal neighbours, no wrap; no-op when cell >= CELLS
pub fn Board.solved(b: Board) -> bool               // every cell dark
pub fn Board.scramble(seed: u64) -> Board           // random presses on the dark board; deterministic per seed; never solved

@derive(Copy, Eq, Show) pub struct Game { pub board: Board, pub moves: u32, pub seed: u64 }
pub fn Game.new(seed: u64) -> Game                  // Board.scramble(seed), 0 moves
pub fn Game.tap(mut g: Game, cell: u64) -> bool     // true when applied; ignored once won or when cell >= CELLS; moves saturates
pub fn Game.won(g: Game) -> bool
pub fn Game.encode(g: Game) -> Vec<u8>              // SNAPSHOT_BYTES: "BLT1", bits u32 LE, moves u32 LE, seed u64 LE
pub fn Game.decode(data: [u8]) -> Option<Game>      // .None on wrong length, magic, or invalid bits
```

## `app/app.blood` (namespace `bloodlights`): state, drawing, updates

```blood
@derive(Copy, Eq) pub enum Msg { Tap(u64), NewGame }
@derive(Copy) pub struct Model { pub game: lights.Game, pub ready: bool, pub entropy: u64, pub dirty: bool }
pub fn Model.restore(snapshot: [u8]) -> Model       // empty or undecodable bytes: ready = false
pub fn Model.observe(mut m: Model, now_ns: u64)     // mixes time into entropy; if !ready starts the first game (ready, dirty = true)
pub fn Model.take_dirty(mut m: Model) -> bool       // returns dirty and clears it
impl ui.App<Msg> for Model                          // `on` sets dirty only when state changed
```

## `host/ios.blood` (namespace `bloodhost.ios`): the game session

`open`, `close`, `event` and `save`, plain Blood functions that `host/screen.blood` calls.
A session lives in `std.hot`. No game logic and no UIKit here.

## `host/`: package `bloodhost`

The UIKit host in Blood, designed in `host-design.md`. `tools/plist.blood` renders `Info.plist`.
The Metal renderer (`metal.blood`, `letters.blood`, `shaders.blood`) and `text/` are designed in `metal-design.md`.
Bundle id `dev.local.bloodlights`, executable `BloodLights`, simulator device `BloodLights POC`.

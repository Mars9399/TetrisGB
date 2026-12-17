import Foundation

var failures = 0

func check(_ condition: Bool, _ message: String) {
    if condition {
        print("  ok   \(message)")
    } else {
        print("  FAIL \(message)")
        failures += 1
    }
}

// MARK: - 1. 重力表

print("[1] 重力表")
check(GBRules.gravity(forLevel: 0) == 53, "Lv0 每格 53 帧")
check(GBRules.gravity(forLevel: 9) == 26, "Lv9 每格 26 帧")
check(GBRules.gravity(forLevel: 15) == 14, "Lv15 每格 14 帧")
check(GBRules.gravity(forLevel: 19) == 7, "Lv19 每格 7 帧")
check(GBRules.gravity(forLevel: 29) == 1, "Lv29 每格 1 帧")
check(GBRules.gravity(forLevel: 40) == 1, "超过上限后保持 1 帧")

// MARK: - 2. 出生位置与旋转形态

print("[2] 出生位置 / 旋转形态")
check(PieceKind.i.spawnX == 3, "I 出生列 3")
check(PieceKind.o.spawnX == 4, "O 出生列 4")
check(PieceKind.t.spawnX == 3, "T 出生列 3")
check(PieceKind.i.states.count == 2, "I 只有两种形态")
check(PieceKind.s.states.count == 2, "S 只有两种形态")
check(PieceKind.z.states.count == 2, "Z 只有两种形态")
check(PieceKind.o.states.count == 1, "O 不旋转")
check(PieceKind.t.states.count == 4, "T 四种形态")
for kind in PieceKind.allCases {
    for state in kind.states {
        check(state.count == 4, "\(kind.letter) 每种形态 4 格")
    }
}

// MARK: - 3. 重力时序

print("[3] 重力时序")
do {
    let engine = TetrisEngine(mode: .a, startLevel: 0)
    engine.start()
    let startY = engine.origin.y
    var frames = 0
    while engine.origin.y == startY && frames < 200 {
        engine.update()
        frames += 1
    }
    check(frames == 53, "Lv0 第 53 帧下落一格（实际 \(frames)）")
}

do {
    let engine = TetrisEngine(mode: .a, startLevel: 9)
    engine.start()
    let startY = engine.origin.y
    var frames = 0
    while engine.origin.y == startY && frames < 100 {
        engine.update()
        frames += 1
    }
    check(frames == 26, "Lv9 第 26 帧下落一格（实际 \(frames)）")
}

// MARK: - 4. DAS 连发

print("[4] 左右连发")
do {
    let engine = TetrisEngine(mode: .a, startLevel: 0)
    engine.start()
    let startX = engine.origin.x
    engine.pressHorizontal(-1)
    check(engine.origin.x == startX - 1, "按下立即移动一格")
    var frames = 0
    while engine.origin.x == startX - 1 && frames < 120 {
        engine.update()
        frames += 1
    }
    check(frames == 16, "按住 16 帧后开始连发（第 \(frames) 帧）")
    engine.releaseHorizontal(-1)
    let frozen = engine.origin.x
    for _ in 0..<40 { engine.update() }
    check(engine.origin.x == frozen, "松开后停止连发（实际 \(engine.origin.x)，期望 \(frozen)）")
}

// MARK: - 5. 软降速度

print("[5] 软降")
do {
    let engine = TetrisEngine(mode: .a, startLevel: 0)
    engine.start()
    let y = engine.origin.y
    engine.setSoftDrop(true, immediate: true)
    engine.setSoftDrop(false)
    check(engine.origin.y == y + 1, "同一帧内轻点下键立即移动一格")
    engine.setSoftDrop(true, immediate: true)
    engine.setSoftDrop(true, immediate: true)
    engine.update()
    check(engine.origin.y == y + 2, "连续按下只在首次触发，第一帧不重复下落")
    engine.update()
    check(engine.origin.y == y + 3, "按住仍每两帧下落一格")
}

do {
    let engine = TetrisEngine(mode: .a, startLevel: 0)
    engine.start()
    let startY = engine.origin.y
    engine.setSoftDrop(true)
    var frames = 0
    while engine.origin.y == startY && frames < 30 {
        engine.update()
        frames += 1
    }
    check(frames == 2, "软降每 2 帧一格（实际 \(frames)）")
}

// MARK: - 6. 单行消除计分

print("[6] 消行计分")
do {
    let bottom: [Int8] = [1, 1, 1, 0, 0, 1, 1, 1, 1, 1]
    let engine = TetrisEngine(mode: .a, startLevel: 0)
    engine.start()
    engine.debugLoad(rowsFromBottom: [bottom], piece: .o, rotation: 0, x: 3, y: 16)
    for _ in 0..<120 { engine.update() }
    check(engine.lines == 1, "单行消除计数为 1（实际 \(engine.lines)）")
    check(engine.score == 40, "Lv0 单行 40 分（实际 \(engine.score)）")
    check(engine.board[16 * 10 + 3] == 0, "消除后原来那一行清空")
    var bottomCount = 0
    for col in 0..<10 where engine.board[17 * 10 + col] != 0 { bottomCount += 1 }
    check(bottomCount == 2, "O 方块上半部落到底行（2 格，实际 \(bottomCount)）")
}

// MARK: - 7. 四行消除计分 + 升级

print("[7] 四行消除 / 升级")
do {
    var rows: [[Int8]] = []
    for _ in 0..<4 {
        rows.append([1, 1, 0, 1, 1, 1, 1, 1, 1, 1])
    }
    let engine = TetrisEngine(mode: .a, startLevel: 0)
    engine.start()
    engine.debugLoad(rowsFromBottom: rows, piece: .i, rotation: 1, x: 0, y: 14)
    var frames = 0
    while engine.phase == .playing && frames < 200 {
        engine.update()
        frames += 1
    }
    check(engine.lines == 4, "四行消除计数为 4（实际 \(engine.lines)）")
    check(engine.score == 1200, "Lv0 四行 1200 分（实际 \(engine.score)）")
}

do {
    var rows: [[Int8]] = []
    for _ in 0..<4 { rows.append([0, 0, 0, 0, 0, 0, 0, 0, 0, 0]) }
    let engine = TetrisEngine(mode: .a, startLevel: 0)
    engine.start()
    engine.debugLoad(rowsFromBottom: rows, piece: .o, rotation: 0, x: 4, y: 15)
    engine.update()
    for _ in 0..<400 { engine.update() }
    check(engine.phase == .playing || engine.phase == .gameOver, "长时间空转不崩溃")
}

// MARK: - 8. 随机对局压力测试

print("[8] 随机对局压力测试")
var seed: UInt32 = 20261021
func rnd(_ bound: Int) -> Int {
    seed = seed &* 1_103_515_245 &+ 12_345
    return Int((seed >> 16) % UInt32(bound))
}

for game in 0..<6 {
    let mode: GameMode = game % 2 == 0 ? .a : .b
    let engine = TetrisEngine(mode: mode, startLevel: game % 10, garbageHeight: game % 6)
    engine.start()
    var frames = 0
    var badCells = 0
    while frames < 60_000 && engine.phase != .gameOver && engine.phase != .won {
        let roll = rnd(100)
        if roll < 10 { engine.rotateCW() }
        else if roll < 16 { engine.rotateCCW() }
        else if roll < 42 { engine.pressHorizontal(-1) }
        else if roll < 68 { engine.pressHorizontal(1) }
        else { engine.releaseHorizontal(-1); engine.releaseHorizontal(1) }
        engine.setSoftDrop(roll > 78)
        engine.update()
        frames += 1
        for value in engine.board where value < 0 || value > 7 { badCells += 1; break }
    }
    check(badCells == 0, "第 \(game + 1) 局盘面数值合法")
    check(engine.phase == .gameOver || engine.phase == .won, "第 \(game + 1) 局正常结束（\(frames) 帧，\(engine.lines) 行，\(engine.score) 分）")
    let expectedLevel = min(GBRules.maxLevel, engine.startLevel + engine.lines / GBRules.linesPerLevel)
    check(engine.level == expectedLevel, "第 \(game + 1) 局等级公式正确（\(engine.level)）")
}

// MARK: - 8.5 按住方向跨方块保留

print("[8.5] 按住方向跨方块")
do {
    let engine = TetrisEngine(mode: .a, startLevel: 0)
    engine.start()
    engine.pressHorizontal(-1)
    var spawned = false
    var lastY = engine.origin.y
    for _ in 0..<3000 {
        engine.update()
        if engine.origin.y == 0 && lastY > 0 { spawned = true; break }
        lastY = engine.origin.y
    }
    check(spawned, "方块锁定后有新方块出生")
    let spawnX = engine.origin.x
    for _ in 0..<20 { engine.update() }
    check(engine.origin.x < spawnX, "按住左键跨越新方块后继续左移（\(spawnX) → \(engine.origin.x)）")
}

// MARK: - 8.6 软降不跨方块

print("[8.6] 软降不跨方块")
do {
    let engine = TetrisEngine(mode: .a, startLevel: 0)
    engine.start()
    engine.setSoftDrop(true)
    var spawned = false
    var lastY = engine.origin.y
    for _ in 0..<3000 {
        engine.update()
        if engine.origin.y == 0 && lastY > 0 { spawned = true; break }
        lastY = engine.origin.y
    }
    check(spawned, "按住下键落底后新方块出生")
    check(engine.softDropActive == false, "新方块不继承软降状态")
    let y0 = engine.origin.y
    var frames = 0
    for _ in 0..<60 { engine.update() }
    check(engine.origin.y > y0, "未重新按下时按普通重力下落")
    engine.setSoftDrop(true)
    let y1 = engine.origin.y
    frames = 0
    while engine.origin.y == y1 && frames < 60 {
        engine.update()
        frames += 1
    }
    check(frames == 2, "重新按下后恢复软降（\(frames) 帧一格）")
}

// MARK: - 8.7 消行动画期间重新按下软降

print("[8.7] 消行动画期间按下软降")
do {
    let bottom: [Int8] = [1, 1, 1, 0, 0, 1, 1, 1, 1, 1]
    let engine = TetrisEngine(mode: .a, startLevel: 0)
    engine.start()
    engine.debugLoad(rowsFromBottom: [bottom], piece: .o, rotation: 0, x: 3, y: 16)
    var frames = 0
    while engine.phase == .playing && frames < 200 {
        engine.update()
        frames += 1
    }
    check(engine.phase == .clearing, "落地后进入消行动画")
    engine.setSoftDrop(true)
    while engine.phase == .clearing { engine.update() }
    check(engine.softDropActive, "消行动画期间按下的软降，新方块仍然生效")
}

// MARK: - 9. B-TYPE 垃圾行

print("[9] B-TYPE 起始垃圾")
do {
    let engine = TetrisEngine(mode: .b, startLevel: 0, garbageHeight: 5)
    engine.start()
    var filled = 0
    for row in 13..<18 {
        var count = 0
        for col in 0..<10 where engine.board[row * 10 + col] != 0 { count += 1 }
        if count == 9 { filled += 1 }
    }
    check(filled == 5, "5 行垃圾每行恰好 9 格（实际 \(filled) 行）")
    var emptyRows = 0
    for row in 0..<13 {
        var count = 0
        for col in 0..<10 where engine.board[row * 10 + col] != 0 { count += 1 }
        if count == 0 { emptyRows += 1 }
    }
    check(emptyRows == 13, "垃圾行以上为空（实际 \(emptyRows) 行）")
}

// MARK: - 10. 结束判定

print("[10] GAME OVER / 通关")
do {
    var rows = [[Int8]](repeating: [Int8](repeating: 0, count: 10), count: 14)
    for i in 0..<4 {
        var row = [Int8](repeating: 1, count: 10)
        row[i % 2 == 0 ? 3 : 6] = 0
        rows.append(row)
    }
    let engine = TetrisEngine(mode: .a, startLevel: 0)
    engine.start()
    engine.debugLoad(rowsFromBottom: rows, piece: .o, rotation: 0, x: 4, y: 14)
    for _ in 0..<200 { engine.update() }
    check(engine.phase == .gameOver, "顶部堆满后判定 GAME OVER（实际 \(engine.phase)）")
}

do {
    let bottom: [Int8] = [1, 1, 1, 0, 0, 1, 1, 1, 1, 1]
    let engine = TetrisEngine(mode: .b, startLevel: 0, garbageHeight: 0)
    engine.start()
    engine.debugSetLines(24)
    engine.debugLoad(rowsFromBottom: [bottom], piece: .o, rotation: 0, x: 3, y: 16)
    for _ in 0..<200 { engine.update() }
    check(engine.phase == .won, "B-TYPE 第 25 行触发通关（实际 \(engine.phase)）")
}

// A-TYPE 长局目标：300 行才通关，299 行不提前结算
do {
    check(GBRules.aTypeTarget == 300 && GameMode.a.targetLines == 300, "A-TYPE 目标线数 = 300")
    check(GBRules.bTypeTarget == 25 && GameMode.b.targetLines == 25, "B-TYPE 仍是 25 行短挑战")

    let bottom: [Int8] = [1, 1, 1, 0, 0, 1, 1, 1, 1, 1]
    let justBefore = TetrisEngine(mode: .a, startLevel: 0)
    justBefore.start()
    justBefore.debugSetLines(GBRules.aTypeTarget - 2)
    justBefore.debugLoad(rowsFromBottom: [bottom], piece: .o, rotation: 0, x: 3, y: 16)
    for _ in 0..<200 { justBefore.update() }
    check(justBefore.lines == GBRules.aTypeTarget - 1 && justBefore.phase != .won,
          "A-TYPE 第 \(GBRules.aTypeTarget - 1) 行不提前通关（实际 \(justBefore.lines) 行 / \(justBefore.phase)）")

    let atTarget = TetrisEngine(mode: .a, startLevel: 0)
    atTarget.start()
    atTarget.debugSetLines(GBRules.aTypeTarget - 1)
    atTarget.debugLoad(rowsFromBottom: [bottom], piece: .o, rotation: 0, x: 3, y: 16)
    for _ in 0..<200 { atTarget.update() }
    check(atTarget.lines == GBRules.aTypeTarget && atTarget.phase == .won,
          "A-TYPE 第 \(GBRules.aTypeTarget) 行触发通关（实际 \(atTarget.lines) 行 / \(atTarget.phase)）")
}

// MARK: - 11. 自定义场地尺寸

print("[11] 自定义场地尺寸")
do {
    check(FieldSize.standard == FieldSize(columns: 10, rows: 18), "默认场地 10 × 18")
    check(FieldSize.standard.isStandard, "默认尺寸标记为掌机原版")
    let clampedSmall = FieldSize(columns: 2, rows: 99)
    check(clampedSmall.columns == 6 && clampedSmall.rows == 24, "越界自动夹到 6..14 / 12..24（\(clampedSmall.label)）")
    let clampedBig = FieldSize(columns: 30, rows: 3)
    check(clampedBig.columns == 14 && clampedBig.rows == 12, "越界自动夹到 6..14 / 12..24（\(clampedBig.label)）")
}

do {
    let engine = TetrisEngine(mode: .a, startLevel: 0, field: FieldSize(columns: 8, rows: 16))
    engine.start()
    check(engine.columns == 8 && engine.rows == 16, "8 × 16 场地生效")
    check(engine.board.count == 128, "盘面格子数 = 8 × 16（实际 \(engine.board.count)）")
    let expected = max(0, (8 - engine.current.boxWidth) / 2)
    check(engine.origin.x == expected, "\(engine.current.letter) 在 8 列场地居中出生（\(engine.origin.x)）")

    // 8 列整行消掉
    engine.debugLoad(rowsFromBottom: [[1, 1, 1, 1, 1, 1, 0, 0]], piece: .o, rotation: 0, x: 6, y: 14)
    var frames = 0
    while engine.lines == 0 && frames < 300 {
        engine.update()
        frames += 1
    }
    check(engine.lines == 1, "8 列场地整行消掉（实际 \(engine.lines) 行）")
}

do {
    let engine = TetrisEngine(mode: .a, startLevel: 0, field: FieldSize(columns: 12, rows: 20))
    engine.start()
    let expected = max(0, (12 - engine.current.boxWidth) / 2)
    check(engine.origin.x == expected, "12 列场地居中出生（x = \(engine.origin.x)）")
    check(engine.board.count == 240, "盘面格子数 = 12 × 20（实际 \(engine.board.count)）")
}

do {
    let engine = TetrisEngine(mode: .b, startLevel: 0, garbageHeight: 3, field: FieldSize(columns: 8, rows: 16))
    engine.start()
    var filled = 0
    for row in 13..<16 {
        var count = 0
        for col in 0..<8 where engine.board[row * 8 + col] != 0 { count += 1 }
        if count == 7 { filled += 1 }
    }
    check(filled == 3, "8 列场地垃圾行每行 7 格（实际 \(filled) 行）")
}

for stage in Challenge.stages {
    let game = TetrisEngine(mode: .b, startLevel: 0, challenge: stage)
    game.start()
    check(game.level == stage.speed && game.targetLines == stage.goal &&
          stage.gaps.enumerated().allSatisfy { index, gap in
              let start = (17 - index) * 10
              return game.board[start + gap] == 0 && game.board[start..<start+10].filter { $0 == 0 }.count == 1
          }, "第 \(stage.id) 关速度、目标和底层缺口")
    game.debugSetLines(stage.goal - 1)
    game.debugLoad(rowsFromBottom: [[1,1,1,0,0,1,1,1,1,1]], piece: .o, rotation: 0, x: 3, y: 16)
    for _ in 0..<100 { game.update() }
    check(game.phase == .won && game.lastClearPoints == game.score, "第 \(stage.id) 关结算和加分提示")
}
for width in FieldSize.columnChoices {
    for height in FieldSize.rowChoices {
        let game = TetrisEngine(mode: .b, startLevel: 0, garbageHeight: 5, field: FieldSize(columns: width, rows: height))
        game.start()
        let valid = game.board.count == width * height && game.currentCells.allSatisfy { (0..<width).contains($0.x) }
        game.debugLoad(rowsFromBottom: [Array(repeating: 1, count: width - 2) + [0,0]], piece: .o, rotation: 0, x: width - 2, y: height - 2)
        for _ in 0..<90 { game.update() }
        check(valid && game.lines == 1, "\(width)×\(height) 出生与边界消行")
    }
}

print(failures == 0 ? "\n全部通过" : "\n失败 \(failures) 项")
exit(failures == 0 ? 0 : 1)

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api.dart';
import '../../core/review_prompt.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';
import 'daily.dart';

/// Sudoku: fill the grid so every row, column and 3×3 box has 1 to 9 once.
/// - Today's Sudoku: free, the same "medium" puzzle for everyone, ranked by mistakes + hints, then time.
/// - Practice: four levels, 5 plays a day (tokens counted by the server, back at midnight). A started game can
///   always be finished, even after leaving the app.
/// Puzzles come from assets/games/sudoku.json (tool/make_sudoku.py: every puzzle has exactly one solution).

// Warm paper by day; a deep slate board at night (dark mode), with the same vermilion and ink-blue accents lifted.
Color get _paper => C.dark ? const Color(0xFF12151C) : const Color(0xFFF7F3EA);
Color get _card => C.dark ? const Color(0xFF1B1F28) : const Color(0xFFFFFDF8);
Color get _ink => C.dark ? const Color(0xFFE8EAF0) : const Color(0xFF1E2433);
Color get _ink2 => C.dark ? const Color(0xFF9AA1B2) : const Color(0xFF5B6275);
Color get _line => C.dark ? const Color(0xFF323846) : const Color(0xFFD9D2C3);
const _accent = Color(0xFFD9481C); // vermilion
Color get _mine => C.dark ? const Color(0xFF7FA6FF) : const Color(0xFF2B4C9B); // deep ink-blue, like a fountain pen
const _wrong = Color(0xFFD92D20);

const sudokuLevels = ['easy', 'medium', 'hard', 'expert'];
const _levelNames = {'easy': 'Easy', 'medium': 'Medium', 'hard': 'Hard', 'expert': 'Expert'};

class SudokuData {
  SudokuData._(this.levels);
  final Map<String, List<(String, String)>> levels;
  static SudokuData? _cache;

  static Future<SudokuData> load() async {
    if (_cache != null) return _cache!;
    final raw = jsonDecode(await rootBundle.loadString('assets/games/sudoku.json')) as Map;
    return _cache = SudokuData._({
      for (final e in raw.entries) e.key as String: [for (final x in e.value as List) ((x as List)[0] as String, x[1] as String)],
    });
  }

  (String, String) puzzle(String level, int n) {
    final l = levels[level]!;
    return l[(n - 1) % l.length];
  }
}

// ---------------------------------------------------------------------------------------------------------- lobby

class SudokuHome extends StatefulWidget {
  const SudokuHome({super.key});

  @override
  State<SudokuHome> createState() => _SudokuHomeState();
}

class _SudokuHomeState extends State<SudokuHome> {
  Map? tokens;
  Map? daily;
  String level = 'easy';
  Map<String, int> progress = {};
  Map? saved; // an unfinished practice game
  bool starting = false;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = apiOf(context);
    final prefs = await SharedPreferences.getInstance();
    level = prefs.getString('sudoku.level') ?? 'easy';
    progress = {for (final l in sudokuLevels) l: prefs.getInt('sudoku.n.$l') ?? 1};
    final s = prefs.getString('sudoku.save.practice');
    saved = s == null ? null : jsonDecode(s) as Map;
    try {
      final t = await api.get('/api/games/tokens') as Map;
      final d = await api.get('/api/daily') as Map;
      if (!mounted) return;
      setState(() {
        tokens = t['SUDOKU'] as Map?;
        daily = d['SUDOKU'] as Map?;
        error = tokens == null ? 'old' : null;
      });
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  int get left => (tokens?['left'] as num?)?.toInt() ?? 0;
  int get max => (tokens?['max'] as num?)?.toInt() ?? 5;

  Future<void> _pickLevel(String l) async {
    HapticFeedback.selectionClick();
    setState(() => level = l);
    (await SharedPreferences.getInstance()).setString('sudoku.level', l);
  }

  Future<void> _practice() async {
    if (starting) return;
    setState(() => starting = true);
    try {
      final t = await apiOf(context).post('/api/games/tokens/SUDOKU/use') as Map;
      if (!mounted) return;
      setState(() => tokens = t);
      await _open(SudokuScreen(level: level, number: progress[level]!));
    } on ApiError catch (e) {
      if (!mounted) return;
      toast(context, e.message);
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => starting = false);
    }
  }

  Future<void> _resume() async {
    final s = saved!;
    await _open(SudokuScreen(level: s['level'] as String, number: (s['number'] as num).toInt()));
  }

  Future<void> _daily() async {
    final d = daily;
    if (d == null) return;
    if (d['done'] == true) {
      await showDailyResult(context, 'SUDOKU', d);
      return;
    }
    await _open(SudokuScreen(level: 'medium', number: (d['puzzle'] as num).toInt(), daily: true));
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = daily;
    final savedLevel = saved?['level'] as String?;
    return Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(
        backgroundColor: _paper,
        surfaceTintColor: _paper,
        foregroundColor: _ink,
        title: Text('Sudoku', style: T.t2.copyWith(color: _ink)),
        actions: [
          IconButton(tooltip: 'How to play', onPressed: () => sudokuHowTo(context), icon: const Icon(Icons.help_outline_rounded)),
          const Padding(padding: EdgeInsets.only(right: 12), child: Center(child: PointsChip())),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
          const Center(child: SizedBox(width: 132, height: 132, child: CustomPaint(painter: _MiniGrid()))),
          const SizedBox(height: 14),
          Text('Nine rows, nine columns, nine boxes.\nEach needs 1 to 9, once.',
              textAlign: TextAlign.center, style: T.body.copyWith(color: _ink2, height: 1.45)),
          const SizedBox(height: 22),
          if (error == 'old')
            _note('Sudoku needs the latest Jhamgat on our side. Pull down to try again in a minute.')
          else if (error != null)
            _note('Couldn\'t reach Jhamgat. Pull down to try again.'),
          // Today's puzzle
          _section('TODAY'),
          _box(
            onTap: d == null ? null : _daily,
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: _accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                alignment: Alignment.center,
                child: Text(d?['done'] == true ? '✓' : '${DateTime.now().day}', style: T.t2.copyWith(color: _accent, fontSize: 20)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d?['done'] == true ? 'You came ${ordinal((d!['rank'] as num).toInt())} today' : 'Today\'s Sudoku',
                      style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 16.5, color: _ink)),
                  const SizedBox(height: 2),
                  Text(
                    d == null
                        ? 'Medium · same puzzle for everyone'
                        : d['done'] == true
                            ? 'of ${d['players']} ${(d['players'] as num) == 1 ? 'player' : 'players'} · tap to see the ranking'
                            : (d['players'] as num? ?? 0) == 0
                                ? 'Medium · free · be the first to finish'
                                : 'Medium · free · ${d['players']} finished so far',
                    style: T.cap.copyWith(color: _ink2),
                  ),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: _ink2),
            ]),
          ),
          const SizedBox(height: 22),
          _section('PRACTICE'),
          if (saved != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _box(
                onTap: _resume,
                border: _accent,
                child: Row(children: [
                  const Icon(Icons.play_circle_fill_rounded, color: _accent, size: 34),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Continue your game', style: T.body.copyWith(fontWeight: FontWeight.w800, color: _ink)),
                      Text('${_levelNames[savedLevel] ?? ''} #${saved!['number']} · ${mmss((saved!['seconds'] as num?)?.toInt() ?? 0)} so far · no play used',
                          style: T.cap.copyWith(color: _ink2)),
                    ]),
                  ),
                ]),
              ),
            ),
          _box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Level picker
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: _paper, borderRadius: BorderRadius.circular(12), border: Border.all(color: _line)),
                child: Row(children: [
                  for (final l in sudokuLevels)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _pickLevel(l),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          height: 38,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: level == l ? _ink : Colors.transparent, borderRadius: BorderRadius.circular(9)),
                          child: Text(_levelNames[l]!,
                              style: T.cap.copyWith(fontWeight: FontWeight.w800, fontSize: 13, color: level == l ? Colors.white : _ink2)),
                        ),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 14),
              Row(children: [
                Text('Puzzle ${progress[level] ?? 1}', style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 16, color: _ink)),
                const Spacer(),
                for (var i = 0; i < max; i++)
                  Padding(
                    padding: const EdgeInsets.only(left: 5),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: i < left ? _accent : _line),
                    ),
                  ),
              ]),
              const SizedBox(height: 4),
              Text(tokens == null ? ' ' : left == 0 ? 'All 5 plays used today · new ones at midnight' : '$left of $max plays left today',
                  style: T.cap.copyWith(color: _ink2)),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: _line,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: tokens == null || left == 0 || starting ? null : _practice,
                  child: Text(starting ? 'Starting…' : 'Start ${_levelNames[level]!.toLowerCase()} puzzle', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(t, style: T.lab.copyWith(color: _ink2, letterSpacing: 1.4, fontSize: 11.5)),
      );

  Widget _note(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Text(t, textAlign: TextAlign.center, style: T.cap.copyWith(color: _wrong)),
      );

  Widget _box({required Widget child, VoidCallback? onTap, Color? border}) => Material(
        color: _card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: border ?? _line, width: border == null ? 1 : 1.5)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(16), child: child)),
      );
}

void sudokuHowTo(BuildContext context) => showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      backgroundColor: _card,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('How to play', style: T.t2.copyWith(color: _ink)),
            const SizedBox(height: 12),
            for (final (i, t) in [
              ('1', 'Every row, column and 3×3 box must hold the numbers 1 to 9, each once.'),
              ('2', 'Tap a square, then a number. Wrong numbers turn red and count as a mistake.'),
              ('✎', 'Notes: switch them on to pencil in the numbers a square could be.'),
              ('💡', 'Stuck? A hint fills in one square. Fewer mistakes and hints earn more stars.'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 28, child: Text(i, style: T.body.copyWith(fontWeight: FontWeight.w900, color: _accent))),
                  Expanded(child: Text(t, style: T.body.copyWith(color: _ink, height: 1.4))),
                ]),
              ),
          ]),
        ),
      ),
    );

// ---------------------------------------------------------------------------------------------------------- game

class SudokuScreen extends StatefulWidget {
  const SudokuScreen({super.key, required this.level, required this.number, this.daily = false});
  final String level;
  final int number;
  final bool daily;

  @override
  State<SudokuScreen> createState() => _SudokuScreenState();
}

class _Move {
  _Move(this.cell, this.value, this.notes);
  final int cell;
  final int value;
  final Set<int> notes;
}

class _SudokuScreenState extends State<SudokuScreen> with WidgetsBindingObserver, TickerProviderStateMixin {
  String? puzzle, solution;
  final values = List<int>.filled(81, 0);
  final notes = List.generate(81, (_) => <int>{});
  final undo = <_Move>[];
  int? selected;
  bool noting = false;
  bool done = false;
  bool paused = false;
  int mistakes = 0;
  int hintsUsed = 0;
  static const maxHints = 3;
  int seconds = 0;
  Timer? clock;
  late final win = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100), animationBehavior: AnimationBehavior.preserve);

  String get _saveKey => widget.daily ? 'sudoku.save.daily' : 'sudoku.save.practice';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock?.cancel();
    win.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed && !done) {
      _save();
      if (!paused) setState(() => paused = true);
    }
  }

  Future<void> _start() async {
    final data = await SudokuData.load();
    final (p, s) = data.puzzle(widget.level, widget.number);
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_saveKey);
    final save = raw == null ? null : jsonDecode(raw) as Map;
    final sameGame = save != null && save['level'] == widget.level && save['number'] == widget.number;
    if (!mounted) return;
    setState(() {
      puzzle = p;
      solution = s;
      for (var i = 0; i < 81; i++) {
        values[i] = int.parse(p[i]);
      }
      if (sameGame) {
        final v = save['values'] as String;
        for (var i = 0; i < 81; i++) {
          values[i] = int.parse(v[i]);
        }
        final n = (save['notes'] as List);
        for (var i = 0; i < 81; i++) {
          notes[i].addAll((n[i] as List).cast<int>());
        }
        mistakes = (save['mistakes'] as num?)?.toInt() ?? 0;
        hintsUsed = (save['hints'] as num?)?.toInt() ?? 0;
        seconds = (save['seconds'] as num?)?.toInt() ?? 0;
      }
    });
    clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || done || paused) return;
      setState(() => seconds++);
      if (seconds % 15 == 0) _save();
    });
  }

  Future<void> _save() async {
    if (puzzle == null || done) return;
    (await SharedPreferences.getInstance()).setString(
        _saveKey,
        jsonEncode({
          'level': widget.level,
          'number': widget.number,
          'values': values.join(),
          'notes': [for (final n in notes) n.toList()],
          'mistakes': mistakes,
          'hints': hintsUsed,
          'seconds': seconds,
        }));
  }

  bool _given(int i) => puzzle![i] != '0';
  int _sol(int i) => int.parse(solution![i]);
  int _row(int i) => i ~/ 9;
  int _col(int i) => i % 9;
  int _box(int i) => (_row(i) ~/ 3) * 3 + _col(i) ~/ 3;
  bool _peer(int a, int b) => _row(a) == _row(b) || _col(a) == _col(b) || _box(a) == _box(b);

  int _remaining(int d) => 9 - List.generate(81, (i) => i).where((i) => values[i] == d && values[i] == _sol(i)).length;

  void _tapCell(int i) {
    if (done || paused) return;
    HapticFeedback.selectionClick();
    setState(() => selected = i);
  }

  void _input(int d) {
    final i = selected;
    if (i == null || done || paused || _given(i)) return;
    if (values[i] != 0 && values[i] == _sol(i)) return; // already right: nothing to change
    if (noting) {
      if (values[i] != 0) return;
      HapticFeedback.selectionClick();
      setState(() {
        undo.add(_Move(i, values[i], {...notes[i]}));
        notes[i].contains(d) ? notes[i].remove(d) : notes[i].add(d);
      });
      return;
    }
    setState(() {
      undo.add(_Move(i, values[i], {...notes[i]}));
      values[i] = d;
      notes[i].clear();
      if (d == _sol(i)) {
        HapticFeedback.lightImpact();
        // A placed number clears itself from the notes around it.
        for (var j = 0; j < 81; j++) {
          if (_peer(i, j)) notes[j].remove(d);
        }
      } else {
        HapticFeedback.heavyImpact();
        mistakes++;
      }
    });
    _save();
    _checkWin();
  }

  void _erase() {
    final i = selected;
    if (i == null || done || _given(i) || (values[i] == 0 && notes[i].isEmpty)) return;
    if (values[i] != 0 && values[i] == _sol(i)) return;
    setState(() {
      undo.add(_Move(i, values[i], {...notes[i]}));
      values[i] = 0;
      notes[i].clear();
    });
  }

  void _undo() {
    if (undo.isEmpty || done) return;
    final m = undo.removeLast();
    setState(() {
      values[m.cell] = m.value;
      notes[m.cell]
        ..clear()
        ..addAll(m.notes);
      selected = m.cell;
    });
  }

  void _hint() {
    if (done || paused || hintsUsed >= maxHints) return;
    // The selected square if it needs one, else the emptiest-looking square with the fewest options.
    var i = selected;
    if (i == null || values[i] == _sol(i)) {
      final open = [for (var j = 0; j < 81; j++) if (values[j] != _sol(j)) j];
      if (open.isEmpty) return;
      open.sort((a, b) => _options(a).compareTo(_options(b)));
      i = open.first;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      hintsUsed++;
      selected = i;
      undo.add(_Move(i!, values[i], {...notes[i]}));
      values[i] = _sol(i);
      notes[i].clear();
      for (var j = 0; j < 81; j++) {
        if (_peer(i, j)) notes[j].remove(values[i]);
      }
    });
    _save();
    _checkWin();
  }

  int _options(int i) {
    final used = <int>{for (var j = 0; j < 81; j++) if (_peer(i, j) && values[j] != 0 && values[j] == _sol(j)) values[j]};
    return 9 - used.length;
  }

  int get _stars {
    final slips = mistakes + hintsUsed;
    return slips == 0 ? 3 : slips <= 2 ? 2 : 1;
  }

  Future<void> _checkWin() async {
    for (var i = 0; i < 81; i++) {
      if (values[i] != _sol(i)) return;
    }
    setState(() {
      done = true;
      selected = null;
    });
    clock?.cancel();
    (await SharedPreferences.getInstance()).remove(_saveKey);
    HapticFeedback.heavyImpact();
    await win.forward();
    if (!mounted) return;
    if (widget.daily) {
      final api = apiOf(context);
      try {
        final r = await api.post('/api/daily/SUDOKU', {'hints': mistakes + hintsUsed, 'seconds': seconds}) as Map;
        ReviewPrompt.happyMoment();
        Points.load(api).catchError((_) => <String, dynamic>{});
        if (!mounted) return;
        await showDailyResult(context, 'SUDOKU', r);
      } catch (e) {
        if (mounted) showErr(context, e);
      }
      if (mounted) Navigator.of(context).pop(true);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('sudoku.n.${widget.level}', widget.number + 1);
    if (_stars == 3) ReviewPrompt.happyMoment();
    if (!mounted) return;
    await showResult(
      context,
      won: true,
      title: '${_levelNames[widget.level]} #${widget.number} solved!',
      subtitle: '${'★' * _stars}${'☆' * (3 - _stars)}   ·   ${mmss(seconds)}   ·   '
          '${mistakes == 0 ? 'no mistakes' : '$mistakes ${mistakes == 1 ? 'mistake' : 'mistakes'}'}${hintsUsed == 0 ? '' : ', $hintsUsed ${hintsUsed == 1 ? 'hint' : 'hints'}'}',
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (_, _) => _save(),
      child: Scaffold(
        backgroundColor: _paper,
        appBar: AppBar(
          backgroundColor: _paper,
          surfaceTintColor: _paper,
          foregroundColor: _ink,
          titleSpacing: 0,
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.daily ? 'Today\'s Sudoku' : '${_levelNames[widget.level]} #${widget.number}', style: T.t2.copyWith(color: _ink, fontSize: 18)),
            Text(widget.daily ? 'Medium · same for everyone' : 'Practice', style: T.cap.copyWith(color: _ink2, fontSize: 12)),
          ]),
          actions: [
            Center(
              child: Text(mmss(seconds), style: T.body.copyWith(fontWeight: FontWeight.w800, color: _ink, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
            IconButton(
              tooltip: paused ? 'Resume' : 'Pause',
              onPressed: done ? null : () => setState(() => paused = !paused),
              icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
            ),
          ],
        ),
        body: puzzle == null
            ? const Center(child: CircularProgressIndicator(color: _accent))
            : SafeArea(
                top: false,
                child: LayoutBuilder(builder: (context, c) {
                  // One column the width of the board: stats, board, tools, numbers. Centred, no loose gaps.
                  final keysH = (c.maxHeight * 0.085).clamp(52.0, 66.0);
                  const statsH = 34.0, toolsH = 68.0, gaps = 36.0;
                  final board = math.min(c.maxWidth - 24, c.maxHeight - keysH - statsH - toolsH - gaps).clamp(240.0, 600.0);
                  return Center(
                    child: SizedBox(
                      width: board,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        SizedBox(
                          height: statsH,
                          child: Row(children: [
                            _stat('Mistakes', '$mistakes', mistakes > 0 ? _wrong : _ink),
                            const SizedBox(width: 16),
                            _stat('Hints', '${maxHints - hintsUsed}', _ink),
                            const Spacer(),
                            Text('★' * _stars + '☆' * (3 - _stars), style: const TextStyle(color: _accent, fontSize: 15, letterSpacing: 2)),
                          ]),
                        ),
                        SizedBox(
                          width: board,
                          height: board,
                          child: Stack(children: [
                            _grid(board),
                            if (paused) _pausedCover(),
                          ]),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          height: toolsH,
                          child: Row(children: [
                            _tool(Icons.undo_rounded, 'Undo', undo.isEmpty ? null : _undo),
                            _tool(Icons.backspace_outlined, 'Erase', _erase),
                            _tool(Icons.edit_outlined, noting ? 'Notes on' : 'Notes', () => setState(() => noting = !noting), active: noting),
                            _tool(Icons.lightbulb_outline_rounded, 'Hint', hintsUsed >= maxHints ? null : _hint, badge: '${maxHints - hintsUsed}'),
                          ]),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          height: keysH,
                          decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
                          child: Row(children: [for (var d = 1; d <= 9; d++) Expanded(child: _key(d))]),
                        ),
                      ]),
                    ),
                  );
                }),
              ),
      ),
    );
  }

  Widget _stat(String label, String value, Color color) => RichText(
        text: TextSpan(style: T.cap.copyWith(color: _ink2, fontSize: 13), children: [
          TextSpan(text: '$label '),
          TextSpan(text: value, style: T.cap.copyWith(color: color, fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _pausedCover() => Positioned.fill(
        child: GestureDetector(
          onTap: () => setState(() => paused = false),
          child: Container(
            decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(10), border: Border.all(color: _ink, width: 2)),
            alignment: Alignment.center,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.play_circle_fill_rounded, size: 64, color: _accent),
              const SizedBox(height: 8),
              Text('Paused · tap to carry on', style: T.body.copyWith(color: _ink, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );

  Widget _grid(double size) {
    final cell = (size - 6) / 9;
    final sel = selected;
    final selValue = sel == null ? 0 : values[sel];
    return Container(
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _ink, width: 2),
        boxShadow: [BoxShadow(color: _ink.withValues(alpha: 0.08), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      padding: const EdgeInsets.all(1),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(children: [
          for (var i = 0; i < 81; i++)
            Positioned(
              left: _col(i) * cell,
              top: _row(i) * cell,
              width: cell,
              height: cell,
              child: _cell(i, cell, sel, selValue),
            ),
          Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Lines()))),
        ]),
      ),
    );
  }

  Widget _cell(int i, double size, int? sel, int selValue) {
    final v = values[i];
    final wrong = v != 0 && v != _sol(i);
    Color bg = _card;
    if (sel != null) {
      if (i == sel) {
        bg = _accent.withValues(alpha: 0.24);
      } else if (selValue != 0 && v == selValue) {
        bg = _accent.withValues(alpha: 0.14);
      } else if (_peer(i, sel)) {
        bg = C.dark ? const Color(0xFF242A36) : const Color(0xFFF1EADC);
      }
    }
    if (wrong) bg = _wrong.withValues(alpha: i == sel ? 0.22 : 0.12);
    // The win ripple: a wave across the board from the top-left.
    final delay = (_row(i) + _col(i)) / 16;
    return Semantics(
      button: true,
      label: 'Row ${_row(i) + 1}, column ${_col(i) + 1}, ${v == 0 ? 'empty' : '$v'}${_given(i) ? ', given' : ''}${wrong ? ', wrong' : ''}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _tapCell(i),
        child: AnimatedBuilder(
          animation: win,
          builder: (_, child) {
            final t = ((win.value - delay * 0.5) * 2).clamp(0.0, 1.0);
            final pulse = math.sin(t * math.pi);
            return Container(color: Color.lerp(bg, _accent.withValues(alpha: 0.35), pulse), child: child);
          },
          child: v != 0
              ? Center(
                  child: Text('$v',
                      style: TextStyle(
                        fontSize: size * 0.56,
                        height: 1,
                        fontWeight: _given(i) ? FontWeight.w800 : FontWeight.w600,
                        color: _given(i) ? _ink : wrong ? _wrong : _mine,
                      )),
                )
              : notes[i].isEmpty
                  ? null
                  : Padding(
                      padding: EdgeInsets.all(size * 0.06),
                      child: GridView.count(
                        crossAxisCount: 3,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: EdgeInsets.zero,
                        children: [
                          for (var d = 1; d <= 9; d++)
                            Center(
                              child: Text(notes[i].contains(d) ? '$d' : '',
                                  style: TextStyle(
                                      fontSize: size * 0.2,
                                      height: 1,
                                      fontWeight: d == selValue ? FontWeight.w900 : FontWeight.w600,
                                      color: d == selValue ? _accent : _ink2)),
                            ),
                        ],
                      ),
                    ),
        ),
      ),
    );
  }

  Widget _tool(IconData icon, String label, VoidCallback? onTap, {bool active = false, String? badge}) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Stack(clipBehavior: Clip.none, children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 44,
                  height: 36,
                  decoration: BoxDecoration(color: active ? _ink : Colors.transparent, borderRadius: BorderRadius.circular(10)),
                  child: Icon(icon, size: 22, color: onTap == null ? _line : active ? Colors.white : _ink),
                ),
                if (badge != null)
                  Positioned(
                    right: -2,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(color: onTap == null ? _line : _accent, borderRadius: BorderRadius.circular(8)),
                      child: Text(badge, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
                    ),
                  ),
              ]),
              const SizedBox(height: 2),
              Text(label, style: T.cap.copyWith(fontSize: 11.5, fontWeight: FontWeight.w700, color: onTap == null ? _line : _ink2)),
            ]),
          ),
        ),
      );

  Widget _key(int d) {
    final left = _remaining(d);
    final gone = left == 0;
    final sel = selected;
    final same = sel != null && values[sel] == d;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: gone ? null : () => _input(d),
      child: Semantics(
        button: true,
        label: noting ? 'Note $d' : 'Put $d',
        hint: '$left left to place',
        excludeSemantics: true,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          FittedBox(
            child: Text('$d',
                style: TextStyle(
                  fontSize: 26,
                  height: 1.05,
                  fontWeight: same ? FontWeight.w800 : FontWeight.w500,
                  color: gone ? _line : noting ? _ink2 : same ? _accent : _ink,
                )),
          ),
          const SizedBox(height: 2),
          // How many are still to place, as a small count; nothing once all nine are in.
          Text(gone ? ' ' : '$left', style: T.cap.copyWith(fontSize: 10, height: 1, color: _ink2.withValues(alpha: 0.7))),
        ]),
      ),
    );
  }
}

/// Thin lines between squares, thick ones between boxes.
class _Lines extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final thin = Paint()
      ..color = _line
      ..strokeWidth = 1;
    final thick = Paint()
      ..color = _ink
      ..strokeWidth = 2;
    for (var k = 1; k < 9; k++) {
      final x = s.width * k / 9, y = s.height * k / 9;
      final p = k % 3 == 0 ? thick : thin;
      canvas.drawLine(Offset(x, 0), Offset(x, s.height), p);
      canvas.drawLine(Offset(0, y), Offset(s.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_Lines old) => false;
}

/// The lobby's little grid: a corner of a puzzle in progress.
class _MiniGrid extends CustomPainter {
  const _MiniGrid();

  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(14));
    canvas.drawRRect(r, Paint()..color = _card);
    canvas.drawRRect(r, Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5);
    final c = s.width / 3;
    canvas.drawRect(Rect.fromLTWH(c, c, c, c), Paint()..color = _accent.withValues(alpha: 0.18));
    for (var k = 1; k < 3; k++) {
      canvas.drawLine(Offset(c * k, 0), Offset(c * k, s.height), Paint()..color = _line..strokeWidth = 1.5);
      canvas.drawLine(Offset(0, c * k), Offset(s.width, c * k), Paint()..color = _line..strokeWidth = 1.5);
    }
    const digits = {0: '5', 2: '3', 4: '7', 6: '9', 8: '1'};
    digits.forEach((i, d) {
      final tp = TextPainter(
        text: TextSpan(text: d, style: TextStyle(fontSize: c * 0.55, fontWeight: FontWeight.w800, color: i == 4 ? _accent : _ink)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((i % 3) * c + (c - tp.width) / 2, (i ~/ 3) * c + (c - tp.height) / 2));
    });
  }

  @override
  bool shouldRepaint(_MiniGrid old) => false;
}

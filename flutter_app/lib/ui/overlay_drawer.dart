import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import 'package:ta_core/overlay_defs.dart';
import 'dialogs.dart';
import 'theme.dart';

const _swatches = <Color>[
  Colors.white,
  Colors.red,
  Colors.pink,
  Colors.purple,
  Colors.deepPurple,
  Colors.indigo,
  Colors.blue,
  Colors.lightBlue,
  Colors.cyan,
  Colors.teal,
  Colors.green,
  Colors.lightGreen,
  Colors.lime,
  Colors.yellow,
  Colors.amber,
  Colors.orange,
  Colors.deepOrange,
  Colors.brown,
  Colors.grey,
  Colors.blueGrey,
];

/// The groups indicators are listed under.
enum OverlayCategory {
  trend('Trend'),
  momentum('Momentum'),
  volatility('Volatility'),
  volume('Volume'),
  levels('Levels');

  final String label;
  const OverlayCategory(this.label);
}

OverlayCategory overlayCategory(OverlayKind kind) => switch (kind) {
  OverlayKind.exponentialMa ||
  OverlayKind.exponentialMaRibbon ||
  OverlayKind.hullMovingAverage ||
  OverlayKind.ichimokuCloud ||
  OverlayKind.kaufmanAdaptiveMa ||
  OverlayKind.simpleMovingAverage ||
  OverlayKind.zeroLagEma ||
  OverlayKind.vwap ||
  OverlayKind.movingVwap ||
  OverlayKind.parabolicSar ||
  OverlayKind.zigZag ||
  OverlayKind.simpleLinearRegression ||
  OverlayKind.averageDirectionalIndex ||
  OverlayKind.aroonUpDown ||
  OverlayKind.aroonOscillator ||
  OverlayKind.ravi ||
  OverlayKind.randomWalkIndex ||
  OverlayKind.superTrend ||
  OverlayKind.trailingStopLoss => OverlayCategory.trend,
  OverlayKind.rsi ||
  OverlayKind.macd ||
  OverlayKind.stochasticOscillator ||
  OverlayKind.cci ||
  OverlayKind.williamsR ||
  OverlayKind.awesomeOscillator ||
  OverlayKind.rateOfChange ||
  OverlayKind.chandeMomentumOscillator ||
  OverlayKind.coppockCurve ||
  OverlayKind.fisherTransform ||
  OverlayKind.ppo ||
  OverlayKind.dpo ||
  OverlayKind.stochasticRsi ||
  OverlayKind.periodicalGrowthRate => OverlayCategory.momentum,
  OverlayKind.bollingerBands ||
  OverlayKind.bollingerBandWidth ||
  OverlayKind.bollingerBandPercentB ||
  OverlayKind.keltnerChannel ||
  OverlayKind.chandelierExitLong ||
  OverlayKind.chandelierExitShort ||
  OverlayKind.standardDeviation ||
  OverlayKind.standardError ||
  OverlayKind.variance ||
  OverlayKind.ulcerIndex ||
  OverlayKind.averageTrueRange ||
  OverlayKind.donchianChannel ||
  OverlayKind.massIndex => OverlayCategory.volatility,
  OverlayKind.volumeBars ||
  OverlayKind.onBalanceVolume ||
  OverlayKind.chaikinMoneyFlow ||
  OverlayKind.accumulationDistribution ||
  OverlayKind.positiveVolume ||
  OverlayKind.moneyFlowIndex ||
  OverlayKind.negativeVolume => OverlayCategory.volume,
  OverlayKind.pivotPoint ||
  OverlayKind.deMarkPivotPoint ||
  OverlayKind.fibonacciReversalSupport ||
  OverlayKind.fibonacciReversalResistance => OverlayCategory.levels,
};

/// The indicator tray: search, a filter per group, and one row per
/// indicator with its switch, settings and colours.
class OverlayDrawer extends StatefulWidget {
  final AppState state;
  final VoidCallback onClose;
  const OverlayDrawer({super.key, required this.state, required this.onClose});

  @override
  State<OverlayDrawer> createState() => _OverlayDrawerState();
}

class _OverlayDrawerState extends State<OverlayDrawer> {
  final Set<OverlayKind> _expanded = {};
  final _search = TextEditingController();
  final _scroll = ScrollController();
  String _query = '';

  /// null = all groups; [_activeOnly] narrows to what is switched on.
  OverlayCategory? _category;
  bool _activeOnly = false;

  late final List<OverlayDef> _defs = [...overlayDefs]
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// A different set of rows starts from its top, with the keyboard away
  /// unless the change came from typing.
  void _show(VoidCallback change, {bool keepKeyboard = false}) {
    setState(change);
    if (!keepKeyboard) FocusManager.instance.primaryFocus?.unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  bool _on(OverlayDef def) => widget.state.overlays[def.kind]!.selected;

  /// Rows to show: group headings (a category) and indicators (a def).
  List<Object> _entries() {
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty) {
      return [
        for (final d in _defs)
          if (d.title.toLowerCase().contains(q)) d,
      ];
    }
    if (_activeOnly) return _defs.where(_on).toList();
    if (_category != null) {
      return [
        for (final d in _defs)
          if (overlayCategory(d.kind) == _category) d,
      ];
    }
    return [
      for (final c in OverlayCategory.values) ...[
        c,
        for (final d in _defs)
          if (overlayCategory(d.kind) == c) d,
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries();
    final activeCount = _defs.where(_on).length;
    // The tray has under half the screen. At the largest accessibility text
    // sizes unlimited scaling clipped the search box and the filter row and
    // left room for less than one indicator, so its text grows only so far.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Material(
        color: appSurface,
        child: Column(
          children: [
            const Divider(height: 1, color: appBorder),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 2, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: Semantics(
                          identifier: 'et_indicator_search',
                          child: TextField(
                            controller: _search,
                            autocorrect: false,
                            textInputAction: TextInputAction.search,
                            style: const TextStyle(fontSize: 14.5),
                            decoration: InputDecoration(
                              hintText: 'Search ${_defs.length} indicators',
                              hintStyle: const TextStyle(
                                color: appTextSecondary,
                                fontSize: 14.5,
                              ),
                              prefixIcon: const Icon(Icons.search, size: 19),
                              prefixIconConstraints: const BoxConstraints(
                                minWidth: 36,
                              ),
                              suffixIcon: _query.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear search',
                                      padding: EdgeInsets.zero,
                                      icon: const Icon(Icons.close, size: 18),
                                      onPressed: () {
                                        _search.clear();
                                        _show(
                                          () => _query = '',
                                          keepKeyboard: true,
                                        );
                                      },
                                    ),
                              isDense: true,
                              filled: true,
                              fillColor: appBackground,
                              contentPadding: EdgeInsets.zero,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(9),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onChanged: (v) =>
                                _show(() => _query = v, keepKeyboard: true),
                          ),
                        ),
                      ),
                    ),
                    Semantics(
                      label: 'used to remove overlays tray',
                      identifier: 'b_collapse_arrow',
                      container: true,
                      button: true,
                      child: IconButton(
                        tooltip: 'Close indicators',
                        icon: const Icon(Icons.keyboard_arrow_down),
                        onPressed: widget.onClose,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                  children: [
                    _FilterChip(
                      label: 'All',
                      selected: !_activeOnly && _category == null,
                      onTap: () => _show(() {
                        _activeOnly = false;
                        _category = null;
                      }),
                    ),
                    _FilterChip(
                      label: 'Active ($activeCount)',
                      selected: _activeOnly,
                      onTap: () => _show(() {
                        _activeOnly = true;
                        _category = null;
                      }),
                    ),
                    for (final c in OverlayCategory.values)
                      _FilterChip(
                        label: c.label,
                        selected: !_activeOnly && _category == c,
                        onTap: () => _show(() {
                          _activeOnly = false;
                          _category = c;
                        }),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          _query.trim().isNotEmpty
                              ? 'No indicators match'
                              : 'No indicators are switched on',
                          style: const TextStyle(color: appTextSecondary),
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.only(bottom: 8),
                      itemCount: entries.length,
                      itemBuilder: (context, i) {
                        final e = entries[i];
                        if (e is OverlayCategory) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                            child: Text(
                              e.label.toUpperCase(),
                              style: const TextStyle(
                                color: appTextSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
                              ),
                            ),
                          );
                        }
                        return _row(e as OverlayDef);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(ParamDef def, double v) =>
      def.isInt ? v.round().toString() : v.toString();

  Widget _row(OverlayDef def) {
    final state = widget.state;
    final setting = state.overlays[def.kind]!;
    final expanded = _expanded.contains(def.kind);
    final summary = [
      for (var p = 0; p < def.params.length; p++)
        _fmt(def.params[p], setting.params[p]),
    ].join(' · ');
    void toggleExpanded() => setState(() {
      if (!_expanded.remove(def.kind)) _expanded.add(def.kind);
    });
    return Column(
      key: ValueKey(def.kind),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const SizedBox(width: 8),
            Semantics(
              identifier: 'sOverlaySelect',
              label: def.title,
              child: Transform.scale(
                scale: 0.82,
                child: Switch(
                  value: setting.selected,
                  onChanged: (v) => state.toggleOverlay(def.kind, v),
                ),
              ),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: InkWell(
                onTap: () => state.toggleOverlay(def.kind, !setting.selected),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    def.title,
                    style: TextStyle(
                      color: appText,
                      fontSize: 15,
                      fontWeight: setting.selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
            Semantics(
              label: '${def.title} settings',
              button: true,
              excludeSemantics: true,
              onTap: toggleExpanded,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: toggleExpanded,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
                  child: Row(
                    children: [
                      if (summary.isNotEmpty)
                        Text(
                          summary,
                          style: const TextStyle(
                            color: appTextSecondary,
                            fontSize: 13.5,
                            fontFeatures: tabularFigures,
                          ),
                        ),
                      Icon(
                        expanded ? Icons.expand_less : Icons.tune,
                        color: appTextSecondary,
                        size: expanded ? 22 : 18,
                      ),
                    ].expand((w) => [w, const SizedBox(width: 6)]).toList(),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (expanded)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            decoration: BoxDecoration(
              color: appBackground,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (def.params.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (var p = 0; p < def.params.length; p++)
                          _ParamField(
                            key: ValueKey('${def.kind.name}_$p'),
                            def: def.params[p],
                            value: setting.params[p],
                            onChanged: (v) => state.setParam(def.kind, p, v),
                          ),
                      ],
                    ),
                  ),
                for (var l = 0; l < def.lines.length; l++)
                  InkWell(
                    onTap: () => _pickColor(def, l),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: state.lineColor(def.kind, l),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: appBorder),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${def.lines[l].label} color',
                              style: const TextStyle(fontSize: 13.5),
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            color: appTextSecondary,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _pickColor(OverlayDef def, int line) async {
    final state = widget.state;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${def.lines[line].label} color'),
        content: SizedBox(
          width: 280,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final c in _swatches)
                InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () {
                    state.setLineColor(def.kind, line, c);
                    closeDialog(context);
                  },
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(color: appBorder),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              state.setLineColor(def.kind, line, null);
              closeDialog(context);
            },
            child: const Text('Default'),
          ),
          TextButton(
            onPressed: () => closeDialog(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: selected ? appAccent.withValues(alpha: 0.2) : appSurfaceHigh,
        borderRadius: BorderRadius.circular(15),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected ? appAccent : appText,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A setting as typed. Keypads in much of the world offer a comma, not a
/// full stop, for decimals.
double? parseParam(String text) => double.tryParse(text.replaceAll(',', '.'));

/// One labelled setting, with the range it accepts underneath.
class _ParamField extends StatefulWidget {
  final ParamDef def;
  final double value;
  final ValueChanged<double> onChanged;
  const _ParamField({
    super.key,
    required this.def,
    required this.value,
    required this.onChanged,
  });

  @override
  State<_ParamField> createState() => _ParamFieldState();
}

class _ParamFieldState extends State<_ParamField> {
  late final TextEditingController _controller = TextEditingController(
    text: _text(widget.value),
  );
  final FocusNode _focus = FocusNode();

  String _text(double v) =>
      widget.def.isInt ? v.round().toString() : v.toString();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _controller.text = _text(widget.value);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final def = widget.def;
    return SizedBox(
      width: 132,
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        keyboardType: TextInputType.numberWithOptions(decimal: !def.isInt),
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            def.isInt ? RegExp(r'[0-9]') : RegExp(r'[0-9.,]'),
          ),
          LengthLimitingTextInputFormatter(6),
        ],
        style: const TextStyle(fontSize: 15, fontFeatures: tabularFigures),
        decoration: InputDecoration(
          labelText: def.label,
          helperText: '${_text(def.min)} to ${_text(def.max)}',
          helperStyle: const TextStyle(color: appTextSecondary, fontSize: 11),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 10,
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
        onChanged: (text) {
          final v = parseParam(text);
          if (v != null && v >= def.min && v <= def.max) widget.onChanged(v);
        },
        onSubmitted: (text) {
          final v = parseParam(text);
          if (v != null) widget.onChanged(v);
          _focus.unfocus();
        },
      ),
    );
  }
}

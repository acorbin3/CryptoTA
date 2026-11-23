import 'package:flutter/material.dart';

import 'dialogs.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../ta/overlay_defs.dart';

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

/// The indicator tray: a switch per indicator, its numeric settings, and
/// (expanded) the colour of each line.
class OverlayDrawer extends StatefulWidget {
  final AppState state;
  final VoidCallback onClose;
  const OverlayDrawer({super.key, required this.state, required this.onClose});

  @override
  State<OverlayDrawer> createState() => _OverlayDrawerState();
}

class _OverlayDrawerState extends State<OverlayDrawer> {
  final Set<OverlayKind> _expanded = {};
  late final List<OverlayDef> _defs = [...overlayDefs]
    ..sort((a, b) => a.kind.index.compareTo(b.kind.index));

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF616161),
      child: Column(
        children: [
          Semantics(
            label: 'used to remove overlays tray',
            identifier: 'b_collapse_arrow',
            container: true,
            button: true,
            child: InkWell(
              onTap: widget.onClose,
              child: const SizedBox(
                height: 32,
                width: double.infinity,
                child: Icon(Icons.keyboard_arrow_down, color: Colors.white),
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: _defs.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: Color(0xFF757575)),
              itemBuilder: (context, i) => _row(_defs[i]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(OverlayDef def) {
    final state = widget.state;
    final setting = state.overlays[def.kind]!;
    final expanded = _expanded.contains(def.kind);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Semantics(
              identifier: 'sOverlaySelect',
              label: def.title,
              child: Switch(
                value: setting.selected,
                onChanged: (v) => state.toggleOverlay(def.kind, v),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: GestureDetector(
                onTap: () => state.toggleOverlay(def.kind, !setting.selected),
                child: Text(
                  def.title,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
              ),
            ),
            for (var p = 0; p < def.params.length; p++)
              _ParamField(
                key: ValueKey('${def.kind.name}_$p'),
                def: def.params[p],
                value: setting.params[p],
                onChanged: (v) => state.setParam(def.kind, p, v),
              ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(
                expanded ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                color: Colors.white,
              ),
              onPressed: () => setState(() {
                if (!_expanded.remove(def.kind)) _expanded.add(def.kind);
              }),
            ),
          ],
        ),
        if (expanded)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var p = 0; p < def.params.length; p++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${def.params[p].label}: ${_fmt(def.params[p], setting.params[p])}'
                      '  (${_fmt(def.params[p], def.params[p].min)} – ${_fmt(def.params[p], def.params[p].max)})',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                for (var l = 0; l < def.lines.length; l++)
                  InkWell(
                    onTap: () => _pickColor(def, l),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: state.lineColor(def.kind, l),
                              border: Border.all(color: Colors.white54),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${def.lines[l].label} color',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                            ),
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

  String _fmt(ParamDef def, double v) =>
      def.isInt ? v.round().toString() : v.toString();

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
                  onTap: () {
                    state.setLineColor(def.kind, line, c);
                    closeDialog(context);
                  },
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: c,
                      border: Border.all(color: Colors.white54),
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
      // show the value actually in use (clamped) once editing ends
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
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: SizedBox(
        width: def.isInt ? 44 : 58,
        child: TextField(
          controller: _controller,
          focusNode: _focus,
          keyboardType: TextInputType.numberWithOptions(decimal: !def.isInt),
          inputFormatters: [
            FilteringTextInputFormatter.allow(
              def.isInt ? RegExp(r'[0-9]') : RegExp(r'[0-9.]'),
            ),
            LengthLimitingTextInputFormatter(6),
          ],
          style: const TextStyle(color: Colors.white, fontSize: 15),
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(vertical: 4),
          ),
          onChanged: (text) {
            final v = double.tryParse(text);
            if (v != null && v >= def.min && v <= def.max) widget.onChanged(v);
          },
          onSubmitted: (text) {
            final v = double.tryParse(text);
            if (v != null) widget.onChanged(v);
            _focus.unfocus();
          },
        ),
      ),
    );
  }
}

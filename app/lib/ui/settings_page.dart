import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../ai/ai_client.dart';
import '../ai/ai_summaries.dart';
import '../ai/providers.dart';
import 'parts.dart';
import 'theme.dart';

/// Settings: the user's own AI key.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.ai});

  final AiSummaries ai;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: ai,
      builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 36, 32, 40),
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text('Settings', style: Type.section.copyWith(color: p.text)),
                ),
                const SizedBox(height: 22),
                Text('AI summaries', style: Type.title.copyWith(color: p.text)),
                const SizedBox(height: 4),
                Text(
                  'Add your own API key to get fuller summaries. When you click “Show more” on a story, your AI reads the '
                  'article and explains it.',
                  style: Type.body.copyWith(color: p.secondary),
                ),
                const SizedBox(height: 16),
                if (ai.keyUnreadable && !ai.isOn) ...[
                  Text(
                    'Your saved key can’t be opened on this computer. Paste it again.',
                    style: Type.body.copyWith(color: p.warning),
                  ),
                  const SizedBox(height: 12),
                ],
                // A new key starts the form again when the connection changes.
                if (ai.connection case final c?) _Connected(ai: ai, connection: c) else _KeyForm(ai: ai),
                const SizedBox(height: 28),
                const _Notes(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.fill,
        borderRadius: BorderRadius.circular(Corner.row),
        border: Border.all(color: p.line, width: 0.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

class _Connected extends StatelessWidget {
  const _Connected({required this.ai, required this.connection});

  final AiSummaries ai;
  final AiConnection connection;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final key = connection.key;
    final hint = key.isEmpty ? 'No key needed' : 'Key ending in ${key.length > 8 ? key.substring(key.length - 4) : '…'}';
    return _Card(
      children: [
        Row(
          children: [
            Icon(CupertinoIcons.checkmark_circle, size: 18, color: p.success),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Connected to ${connection.provider.name}', style: Type.headline.copyWith(color: p.text)),
                  Text(hint, style: Type.caption.copyWith(color: p.secondary)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            MainButton(label: 'Remove key', onTap: ai.disconnect),
          ],
        ),
        const SizedBox(height: 16),
        const _Label('Model'),
        if (ai.models.isEmpty)
          Text(connection.model, style: Type.body.copyWith(color: p.text))
        else
          _Choice(
            value: connection.model,
            options: {
              for (final m in {connection.model, ...ai.models}) m: m,
            },
            onChanged: ai.setModel,
          ),
        if (connection.provider.note.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(connection.provider.note, style: Type.caption.copyWith(color: p.secondary)),
        ],
      ],
    );
  }
}

class _KeyForm extends StatefulWidget {
  const _KeyForm({required this.ai});

  final AiSummaries ai;

  @override
  State<_KeyForm> createState() => _KeyFormState();
}

class _KeyFormState extends State<_KeyForm> {
  final _key = TextEditingController();
  final _url = TextEditingController();
  final _model = TextEditingController();
  AiProvider _provider = AiProvider.all.first;
  bool _hidden = true;
  bool _busy = false;
  String _step = '';
  bool _saving = false;
  int _run = 0;
  String? _error;

  @override
  void dispose() {
    _key.dispose();
    _url.dispose();
    _model.dispose();
    super.dispose();
  }

  void _keyChanged(String value) {
    final found = AiProvider.detect(value);
    setState(() {
      if (found != null && !_provider.isCustom) _provider = found;
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    final run = ++_run;
    setState(() {
      _busy = true;
      _saving = false;
      _error = null;
    });
    String? error;
    final service = _provider;
    try {
      await widget.ai.connect(
        AiConnection(
          provider: _provider,
          key: _key.text.trim(),
          customUrl: _provider.isCustom ? _url.text.trim() : '',
          model: _model.text.trim(),
        ),
        onStep: (step) {
          if (!mounted || run != _run) return;
          final name = service.isCustom ? 'the service' : service.name;
          setState(() {
            _saving = step == KeyCheck.saving;
            _step = switch (step) {
              KeyCheck.listing => 'Step 1 of 3: checking the key with $name',
              KeyCheck.testing => 'Step 2 of 3: waiting for a test answer from $name. This can take a minute or more.',
              KeyCheck.saving => 'Step 3 of 3: saving the key on this computer',
            };
          });
        },
      );
    } on AiException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Something went wrong. Check the key and try again.';
    }
    if (!mounted || run != _run) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  void _cancel() {
    widget.ai.cancelCheck();
    setState(() {
      _run++;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return _Card(
      children: [
        const _Label('API key'),
        _Field(
          controller: _key,
          hint: _provider.keyHint.isEmpty ? 'Paste your key' : 'Paste your key (${_provider.keyHint})',
          label: 'API key',
          hidden: _hidden,
          onChanged: _keyChanged,
          onSubmitted: _save,
          trailing: Pressable(
            onTap: () => setState(() => _hidden = !_hidden),
            label: _hidden ? 'Show key' : 'Hide key',
            builder: (_, hover, _) => Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(
                _hidden ? CupertinoIcons.eye : CupertinoIcons.eye_slash,
                size: 16,
                color: hover ? p.text : p.secondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        const _Label('Service'),
        _Choice(
          value: _provider.id,
          options: {for (final a in AiProvider.all) a.id: a.name},
          onChanged: (id) => setState(() {
            _provider = AiProvider.byId(id);
            _error = null;
          }),
        ),
        const SizedBox(height: 8),
        Text(_provider.note, style: Type.caption.copyWith(color: p.secondary)),
        if (_provider.isCustom) ...[
          const SizedBox(height: 14),
          const _Label('Address'),
          _Field(controller: _url, hint: 'https://example.com/v1', label: 'Service address', onSubmitted: _save),
        ],
        const SizedBox(height: 14),
        const _Label('Model (optional)'),
        _Field(controller: _model, hint: 'Leave empty to choose one for you', label: 'Model', onSubmitted: _save),
        if (_error case final error?) ...[
          const SizedBox(height: 14),
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(CupertinoIcons.exclamationmark_triangle, size: 15, color: p.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(error, style: Type.body.copyWith(color: p.text)),
                ),
              ],
            ),
          ),
        ],
        if (_busy) ...[
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              minHeight: 4,
              color: p.text,
              backgroundColor: p.line,
              semanticsLabel: 'Checking your key',
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(_step, style: Type.caption.copyWith(color: p.secondary)),
          ),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            MainButton(label: _busy ? 'Checking…' : 'Check and save', onTap: _save),
            if (_busy && !_saving) MainButton(label: 'Cancel', onTap: _cancel),
            if (!_busy && _provider.keyPage.isNotEmpty)
              Pressable(
                onTap: () => openLink(_provider.keyPage),
                label: 'Get a ${_provider.name} key',
                link: true,
                radius: 6,
                builder: (_, hover, _) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Get a ${_provider.name} key',
                        style: Type.body.copyWith(fontWeight: FontWeight.w600, color: hover ? p.text : p.secondary),
                      ),
                      const SizedBox(width: 4),
                      Icon(CupertinoIcons.arrow_up_right, size: 12, color: hover ? p.text : p.secondary),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// What a key must be able to do, and what happens with it.
class _Notes extends StatelessWidget {
  const _Notes();

  static const _needs = [
    (
      'An API key, not a subscription',
      'Plans like ChatGPT Plus or Claude Pro don’t include one. Create the key on the service’s developer site.',
    ),
    (
      'Free quota or credit',
      'Each story you open uses one request of up to 1,500 words in and 300 out. Paid services charge you for it.',
    ),
    (
      'Access to a text (chat) model',
      'Keys only for images, speech or administration won’t work. The model should read at least 8,000 tokens.',
    ),
    ('Permission to list and use models', 'If the key has limited permissions, allow both.'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget note(IconData icon, String title, String body) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: p.secondary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Type.body.copyWith(fontWeight: FontWeight.w600, color: p.text),
                ),
                Text(body, style: Type.body.copyWith(color: p.secondary)),
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('What your key needs', style: Type.title.copyWith(color: p.text)),
        for (final (title, body) in _needs) note(CupertinoIcons.checkmark, title, body),
        const SizedBox(height: 28),
        Text('Your key stays private', style: Type.title.copyWith(color: p.text)),
        note(
          CupertinoIcons.lock,
          'Encrypted on this computer',
          'It is kept in the system’s password store. On a Mac it is also encrypted with the security chip, so a copied file '
              'can’t be opened on another computer. Eosyn’s makers never receive it.',
        ),
        note(
          CupertinoIcons.arrow_up_right,
          'Sent only to the service you choose',
          'Always over a protected connection. That service also receives the text of the stories you open.',
        ),
        note(
          CupertinoIcons.shield,
          'Two good habits',
          'Create a separate key just for Eosyn, and set a spending limit on the service’s site. If you think a key leaked, '
              'delete it there; removing it here does not cancel it.',
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: Type.caption.copyWith(fontWeight: FontWeight.w600, color: Palette.of(context).secondary),
    ),
  );
}

BoxDecoration _box(Palette p) => BoxDecoration(
  color: p.background,
  borderRadius: BorderRadius.circular(Corner.item),
  border: Border.all(color: p.line),
);

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    required this.label,
    required this.onSubmitted,
    this.onChanged,
    this.hidden = false,
    this.trailing,
  });

  final TextEditingController controller;
  final String hint;
  final String label;
  final VoidCallback onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool hidden;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      height: 36,
      padding: EdgeInsets.only(left: 12, right: trailing == null ? 12 : 2),
      decoration: _box(p),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              label: label,
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                onSubmitted: (_) => onSubmitted(),
                obscureText: hidden,
                autocorrect: false,
                enableSuggestions: false,
                style: Type.body.copyWith(color: p.text),
                cursorHeight: 15,
                cursorWidth: 1.5,
                decoration: InputDecoration.collapsed(
                  hintText: hint,
                  hintStyle: Type.body.copyWith(color: p.secondary),
                ),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.value, required this.options, required this.onChanged});

  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: _box(p),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          isDense: true,
          menuMaxHeight: 360,
          dropdownColor: p.raised,
          focusColor: Colors.transparent,
          borderRadius: BorderRadius.circular(Corner.item),
          icon: Icon(CupertinoIcons.chevron_up_chevron_down, size: 13, color: p.secondary),
          style: DefaultTextStyle.of(context).style.merge(Type.body.copyWith(color: p.text)),
          items: [
            for (final e in options.entries)
              DropdownMenuItem(
                value: e.key,
                child: Text(e.value, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => v == null ? null : onChanged(v),
        ),
      ),
    );
  }
}

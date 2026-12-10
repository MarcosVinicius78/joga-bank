import 'package:flutter/material.dart';

import '../models/game_state.dart';

class FinancialOperationScreen extends StatefulWidget {
  const FinancialOperationScreen({
    super.key,
    required this.title,
    required this.fields,
    required this.onSubmit,
    this.formKey,
  });

  final String title;
  final List<Widget> fields;
  final Future<void> Function() onSubmit;
  final GlobalKey<FormState>? formKey;

  @override
  State<FinancialOperationScreen> createState() =>
      _FinancialOperationScreenState();
}

class PlayerChoiceStrip extends StatefulWidget {
  const PlayerChoiceStrip({
    super.key,
    required this.players,
    required this.initialPlayerId,
    required this.onSelected,
  });

  final List<PlayerAccount> players;
  final String? initialPlayerId;
  final ValueChanged<String> onSelected;

  @override
  State<PlayerChoiceStrip> createState() => _PlayerChoiceStripState();
}

class _PlayerChoiceStripState extends State<PlayerChoiceStrip> {
  late String? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialPlayerId;
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Destinatário',
              style: TextStyle(fontSize: 12, color: Color(0xFF52606D))),
          const SizedBox(height: 8),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: widget.players.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final player = widget.players[index];
                final selected = player.id == _selected;
                return InkWell(
                  onTap: () {
                    setState(() => _selected = player.id);
                    widget.onSelected(player.id);
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 92,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFFE5F7EF)
                          : const Color(0xFFF3F6F7),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                          color: selected
                              ? const Color(0xFF167C5A)
                              : const Color(0xFFD5E0DC),
                          width: selected ? 2 : 1),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: Color(player.colorValue),
                          child: Text(player.avatar,
                              style: const TextStyle(fontSize: 20)),
                        ),
                        const SizedBox(height: 4),
                        Text(player.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      );
}

class _FinancialOperationScreenState extends State<FinancialOperationScreen> {
  bool _sending = false;

  Future<void> _submit() async {
    if (widget.formKey != null && !widget.formKey!.currentState!.validate())
      return;
    setState(() => _sending = true);
    await widget.onSubmit();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F8F7),
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF167C5A), Color(0xFF0D654A)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x22102A43),
                    blurRadius: 16,
                    offset: Offset(0, 7),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.account_balance_wallet_outlined,
                        color: Colors.white),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Preencha os dados da operação',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Card(
              color: Colors.white,
              elevation: 1,
              shadowColor: const Color(0x1A102A43),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Form(
                  key: widget.formKey,
                  child: Column(
                    children: [
                      for (var i = 0; i < widget.fields.length; i++) ...[
                        if (i > 0) const SizedBox(height: 14),
                        widget.fields[i],
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _sending ? null : _submit,
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(_sending ? 'Enviando...' : 'Confirmar operação'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF102A43),
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _sending ? null : () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    );
  }
}

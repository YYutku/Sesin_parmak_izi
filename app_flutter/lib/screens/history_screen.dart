import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/app_theme.dart';
import '../models/risk_models.dart';
import '../services/history_store.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final HistoryStore _store = HistoryStore();
  List<CallRecord> _records = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await _store.load();
    if (!mounted) return;
    setState(() {
      _records = r;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMMM y · HH:mm', 'tr');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Geçmiş'),
        actions: [
          IconButton(
            tooltip: 'Geçmişi temizle',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: _records.isEmpty
                ? null
                : () async {
                    await _store.clear();
                    await _load();
                  },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _records.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Henüz kayıt yok. Korunan görüşmeler ve analiz edilen '
                      'ses dosyaları burada listelenir.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 17, color: AppColors.muted),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _records.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final r = _records[i];
                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        leading:
                            Icon(r.level.icon, color: r.level.color, size: 34),
                        title: Text(r.source,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          '${fmt.format(r.time)}\n'
                          '${r.level.title} · risk '
                          '${r.riskScore.toStringAsFixed(0)} · '
                          '${r.analyzedChunks} parça',
                          style: const TextStyle(height: 1.4),
                        ),
                        isThreeLine: true,
                      ),
                    );
                  },
                ),
    );
  }
}

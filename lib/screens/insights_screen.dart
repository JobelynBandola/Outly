import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Tourism recovery insights for SDG 8 (decent work and economic growth).
///
/// Everything shown here comes from assets/insights.json, which is written by
/// the Data Science analysis (analysis/outly_eda.py). Nothing is hard-coded,
/// so running the analysis again and replacing the JSON updates the screen.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  late final Future<Map<String, dynamic>?> insights = load();

  static Future<Map<String, dynamic>?> load() async {
    try {
      final raw = await rootBundle.loadString('assets/insights.json');
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded['home'] is Map) {
        return decoded;
      }
    } catch (_) {
      // Fall through to the empty state.
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Travel insights')),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: insights,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data;
          if (data == null) {
            return const Padding(
              padding: EdgeInsets.all(20),
              child: MessageCard('Insights are not available yet.'),
            );
          }
          return content(context, data);
        },
      ),
    );
  }

  double? asDouble(Object? value) => value is num ? value.toDouble() : null;

  List<String> strings(Object? value) =>
      value is List ? [for (final item in value) item.toString()] : const [];

  Map<String, double> numbers(Object? value) {
    if (value is! Map) return const {};
    return {
      for (final entry in value.entries)
        if (entry.value is num)
          entry.key.toString(): (entry.value as num).toDouble(),
    };
  }

  double maxOf(Iterable<double> values, double floor) {
    var best = floor;
    for (final value in values) {
      if (value > best) best = value;
    }
    return best;
  }

  Widget content(BuildContext context, Map<String, dynamic> data) {
    final home = data['home'] as Map;
    final name = home['name']?.toString() ?? 'Your country';
    final latestYear = data['latest_year']?.toString() ?? '';
    final baseYear = data['baseline_year']?.toString() ?? '';
    final latestPct = asDouble(home['latest_percent_of_2019']);
    final yearPct = numbers(home['percent_of_2019']);
    final fewer = asDouble(home['visitors_below_baseline']);
    final troughYear = home['trough_year']?.toString();
    final troughPct = asDouble(home['trough_percent_of_2019']);
    final rank = home['rank_by_recovery'];
    final rankOf = home['rank_of'];

    final asean = data['asean'];
    final aseanLatest = asean is Map
        ? numbers(asean['percent_of_2019'])[latestYear]
        : null;

    final countries = <MapEntry<String, double>>[];
    final countryList = data['countries'];
    if (countryList is List) {
      for (final item in countryList) {
        if (item is Map &&
            item['name'] != null &&
            item['latest_percent_of_2019'] is num) {
          countries.add(
            MapEntry(
              item['name'].toString(),
              (item['latest_percent_of_2019'] as num).toDouble(),
            ),
          );
        }
      }
    }

    final markets = <MapEntry<String, double>>[];
    final topMarkets = data['top_markets'];
    if (topMarkets is Map && topMarkets['items'] is List) {
      for (final item in topMarkets['items'] as List) {
        if (item is Map &&
            item['country'] != null &&
            item['share_percent'] is num) {
          markets.add(
            MapEntry(
              item['country'].toString(),
              (item['share_percent'] as num).toDouble(),
            ),
          );
        }
      }
    }
    final marketYear = topMarkets is Map ? topMarkets['year'] : null;

    final notes = strings(data['notes']);
    final source = data['source']?.toString() ?? '';

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data['title']?.toString() ?? 'Travel insights',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 22,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'SDG 8 · Decent work and economic growth. Tourism supports '
                  'jobs and local businesses, so how much it has recovered '
                  'matters.',
                  style: TextStyle(color: context.muted, height: 1.4),
                ),
              ],
            ),
          ),
        ),
        if (latestPct != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$name in $latestYear',
                      style: TextStyle(
                        color: context.muted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${latestPct.toStringAsFixed(1)}%',
                      style: TextStyle(
                        color: context.brandColor,
                        fontWeight: FontWeight.w900,
                        fontSize: 44,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      [
                        'of the visitor arrivals it had in $baseYear.',
                        if (fewer != null && fewer > 0)
                          'That is about ${(fewer / 1e6).toStringAsFixed(1)} '
                              'million fewer visitors.',
                        if (aseanLatest != null)
                          'ASEAN overall is at ${aseanLatest.toStringAsFixed(1)}%.',
                      ].join(' '),
                      style: const TextStyle(height: 1.4),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (yearPct.isNotEmpty)
          section('Collapse and recovery', [
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  children: [
                    for (final entry in yearPct.entries)
                      barRow(
                        context,
                        entry.key,
                        entry.value,
                        maxOf(yearPct.values, 100),
                        highlight: entry.key == latestYear,
                        valueText: '${entry.value.toStringAsFixed(1)}%',
                        labelWidth: 44,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Share of $baseYear visitor arrivals, by year.'
              '${troughYear != null && troughPct != null ? ' The low point was ${troughPct.toStringAsFixed(1)}% in $troughYear.' : ''}',
              style: TextStyle(color: context.muted, fontSize: 12),
            ),
          ], icon: Icons.show_chart),
        if (countries.isNotEmpty)
          section('How ASEAN countries compare', [
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  children: [
                    for (final entry in countries)
                      barRow(
                        context,
                        entry.key,
                        entry.value,
                        maxOf(countries.map((e) => e.value), 100),
                        highlight: entry.key == name,
                        valueText: '${entry.value.toStringAsFixed(0)}%',
                        labelWidth: 112,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Visitor arrivals in $latestYear as a share of $baseYear.'
              '${rank != null && rankOf != null ? ' $name ranks $rank of $rankOf.' : ''}',
              style: TextStyle(color: context.muted, fontSize: 12),
            ),
          ], icon: Icons.public),
        if (markets.isNotEmpty)
          section(
            marketYear == null
                ? 'Where visitors come from'
                : 'Where visitors come from, $marketYear',
            [
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    children: [
                      for (final entry in markets)
                        barRow(
                          context,
                          entry.key,
                          entry.value,
                          maxOf(markets.map((e) => e.value), 1),
                          highlight: false,
                          valueText: '${entry.value.toStringAsFixed(1)}%',
                          labelWidth: 112,
                        ),
                    ],
                  ),
                ),
              ),
            ],
            icon: Icons.flight_land_outlined,
          ),
        section('What this means for your outing', [
          const MessageCard(
            'Tourism has not fully returned, and many jobs and small '
            'businesses depend on it. Choosing local shops and eateries '
            'as stops on your outing keeps income in the community.',
          ),
        ], icon: Icons.lightbulb_outline),
        const SizedBox(height: 20),
        if (source.isNotEmpty || notes.isNotEmpty)
          Text(
            [if (source.isNotEmpty) 'Source: $source', ...notes].join('\n'),
            style: TextStyle(color: context.muted, fontSize: 12, height: 1.4),
          ),
      ],
    );
  }

  Widget barRow(
    BuildContext context,
    String label,
    double value,
    double max, {
    required bool highlight,
    required String valueText,
    required double labelWidth,
  }) {
    final color = highlight
        ? context.brandColor
        : context.brandColor.withAlpha(90);
    final fraction = max <= 0 ? 0.0 : (value / max).clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fraction,
                child: Container(
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 52,
            child: Text(
              valueText,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

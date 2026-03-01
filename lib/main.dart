import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'config/app_config.dart';
import 'services/call_detection_service.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static const _darkSeed = Color(0xFF6C63FF);

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => CallDetectionService()..initialize(),
      child: MaterialApp(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: _darkSeed,
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
          cardTheme: CardThemeData(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            elevation: 0,
            color: const Color(0xFF1E1E2E),
          ),
          scaffoldBackgroundColor: const Color(0xFF121220),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF121220),
            elevation: 0,
            centerTitle: true,
          ),
        ),
        home: const MyHomePage(),
      ),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> with WidgetsBindingObserver, TickerProviderStateMixin {
  bool _debugExpanded = false;
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Re-checks current phone state when app comes to foreground
      // This fixes the issue where app thinks "No call" if you left and came back
      // Note: We don't need to manually re-check PhoneState.stream as the listener 
      // is always active in the service, but we can trigger a UI refresh if needed.
      context.read<CallDetectionService>().refreshPermissions();
      context.read<CallDetectionService>().onAppLifecycleChanged('resumed');
    } else {
      context.read<CallDetectionService>().onAppLifecycleChanged(state.name);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_outlined, color: Theme.of(context).colorScheme.primary, size: 24),
            const SizedBox(width: 8),
            const Text(
              AppConfig.appName,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            ),
          ],
        ),
      ),
      body: Consumer<CallDetectionService>(
        builder: (context, service, child) {
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Column(
              children: [
                // Hero status card
                _buildHeroCard(service),
                const SizedBox(height: 16),

                // Timeline Results
                if (service.timelineResults.isNotEmpty) ...[
                  _buildTimelineCard(service),
                  const SizedBox(height: 16),
                ],

                // Action buttons
                _buildActionSection(service),
                const SizedBox(height: 16),

                // Debug (collapsible)
                _buildDebugCard(service),
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Hero Card: combines status + result + recording indicator ──
  Widget _buildHeroCard(CallDetectionService service) {
    final isAnalyzing = service.analysisResult == 'Analyzing...';
    final isAI = service.analysisResult.contains('AI');
    final isHuman = service.analysisResult.contains('Human');
    final isRecording = service.isRecording;

    // Determine state color
    Color accent;
    IconData stateIcon;
    String subtitle;

    if (isAI) {
      accent = const Color(0xFFFF4D6A);
      stateIcon = Icons.warning_rounded;
      subtitle = 'AI Voice Detected';
    } else if (isHuman) {
      accent = const Color(0xFF4ADE80);
      stateIcon = Icons.verified_user_rounded;
      subtitle = 'Human Voice Verified';
    } else if (isAnalyzing) {
      accent = const Color(0xFF6C63FF);
      stateIcon = Icons.graphic_eq_rounded;
      subtitle = 'Analyzing audio...';
    } else if (isRecording) {
      accent = const Color(0xFFFBBF24);
      stateIcon = Icons.mic;
      subtitle = 'Recording in progress';
    } else {
      accent = Colors.grey;
      stateIcon = Icons.shield_outlined;
      subtitle = service.analysisResult;
    }

    return Card(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withOpacity(0.15),
              accent.withOpacity(0.05),
            ],
          ),
          border: Border.all(color: accent.withOpacity(0.3), width: 1),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // Animated icon
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                final scale = isRecording || isAnalyzing
                    ? 1.0 + _pulseController.value * 0.15
                    : 1.0;
                return Transform.scale(
                  scale: scale,
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.withOpacity(0.2),
                      boxShadow: isRecording || isAnalyzing
                          ? [BoxShadow(color: accent.withOpacity(0.3), blurRadius: 20, spreadRadius: 2)]
                          : null,
                    ),
                    child: Icon(stateIcon, size: 40, color: accent),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),

            // Main result text
            Text(
              isAI
                  ? 'AI Generated'
                  : isHuman
                      ? 'Human'
                      : isAnalyzing
                          ? 'Scanning...'
                          : isRecording
                              ? 'Listening'
                              : 'Ready',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: accent,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade400,
              ),
            ),

            // Confidence bar
            if (service.confidence > 0) ...[
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${(service.confidence * 100).toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text('confidence', style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: service.confidence,
                  backgroundColor: Colors.white.withOpacity(0.1),
                  valueColor: AlwaysStoppedAnimation<Color>(accent),
                  minHeight: 6,
                ),
              ),
            ],

            // Recording badge
            if (isRecording) ...[
              const SizedBox(height: 16),
              AnimatedBuilder(
                animation: _pulseController,
                builder: (context, _) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF4D6A).withOpacity(0.15 + _pulseController.value * 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFFF4D6A).withOpacity(0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: Color.lerp(
                              const Color(0xFFFF4D6A).withOpacity(0.5),
                              const Color(0xFFFF4D6A),
                              _pulseController.value,
                            ),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          service.isCallRecording ? 'CALL RECORDING' : 'RECORDING',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFFF4D6A),
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Action Section ──
  Widget _buildActionSection(CallDetectionService service) {
    if (service.isCallRecording) {
      return Card(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.blue.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.phone_in_talk, color: Colors.blue.shade300, size: 20),
              const SizedBox(width: 10),
              Text(
                'Live call analysis active',
                style: TextStyle(color: Colors.blue.shade300, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        // Record row
        Row(
          children: [
            Expanded(
              child: _buildActionButton(
                icon: service.isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                label: service.isRecording ? 'Stop' : 'Record',
                color: service.isRecording ? const Color(0xFFFF4D6A) : const Color(0xFF4ADE80),
                onPressed: service.isRecording
                    ? () => service.stopManualRecording()
                    : () => service.startManualRecording(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildActionButton(
                icon: Icons.folder_open_rounded,
                label: 'Browse MP3',
                color: const Color(0xFF6C63FF),
                onPressed: service.isRecording ? null : () => service.pickAndAnalyzeFile(),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    VoidCallback? onPressed,
  }) {
    final disabled = onPressed == null;
    return Material(
      color: disabled ? Colors.grey.shade900 : color.withOpacity(0.15),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: disabled ? Colors.grey.shade800 : color.withOpacity(0.4),
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: disabled ? Colors.grey.shade600 : color, size: 28),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  color: disabled ? Colors.grey.shade600 : color,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTimelineCard(CallDetectionService service) {
    final entries = service.timelineResults;
    final aiCount = entries.where((e) => e.isAI).length;
    final humanCount = entries.where((e) => e.isHuman).length;
    final errorCount = entries.where((e) => e.isError).length;

    String verdict;
    Color verdictColor;
    if (entries.isEmpty) {
      verdict = 'No results';
      verdictColor = Colors.grey;
    } else if (aiCount > humanCount) {
      verdict = 'AI Generated';
      verdictColor = const Color(0xFFFF4D6A);
    } else if (humanCount > aiCount) {
      verdict = 'Human Voice';
      verdictColor = const Color(0xFF4ADE80);
    } else {
      verdict = 'Inconclusive';
      verdictColor = const Color(0xFFFBBF24);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.timeline_rounded, size: 18, color: Color(0xFF6C63FF)),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Timeline',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
                if (entries.isNotEmpty)
                  InkWell(
                    onTap: () => service.clearTimeline(),
                    child: Icon(Icons.clear_all, size: 18, color: Colors.grey.shade600),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            // Summary chips
            Row(
              children: [
                _buildChip('Human', humanCount, const Color(0xFF4ADE80)),
                const SizedBox(width: 6),
                _buildChip('AI', aiCount, const Color(0xFFFF4D6A)),
                if (errorCount > 0) ...[
                  const SizedBox(width: 6),
                  _buildChip('Err', errorCount, const Color(0xFFFBBF24)),
                ],
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: verdictColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: verdictColor.withOpacity(0.3)),
                  ),
                  child: Text(
                    verdict,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: verdictColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: entries.length,
                separatorBuilder: (_, __) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final e = entries[index];
                  final color = e.isAI
                      ? const Color(0xFFFF4D6A)
                      : e.isHuman
                          ? const Color(0xFF4ADE80)
                          : const Color(0xFFFBBF24);

                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: color.withOpacity(0.15)),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 64,
                          child: Text(
                            e.timeRange,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.grey.shade300,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                        Icon(
                          e.isAI ? Icons.warning_rounded : e.isHuman ? Icons.check_circle_rounded : Icons.error_rounded,
                          color: color,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            e.isError ? 'Error' : e.result,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color),
                          ),
                        ),
                        if (!e.isError) ...[
                          SizedBox(
                            width: 40,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: e.confidence,
                                backgroundColor: Colors.white.withOpacity(0.08),
                                valueColor: AlwaysStoppedAnimation<Color>(color),
                                minHeight: 5,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${(e.confidence * 100).toStringAsFixed(0)}%',
                            style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChip(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label $count',
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  Widget _buildDebugCard(CallDetectionService service) {
    String shortBody(String? body) {
      if (body == null || body.isEmpty) return '-';
      final normalized = body.replaceAll(RegExp(r'\s+'), ' ').trim();
      const maxLen = 220;
      return normalized.length <= maxLen ? normalized : '${normalized.substring(0, maxLen)}…';
    }

    String fmtPerm(dynamic status) {
      if (status == null) return 'unknown';
      final s = status.toString();
      return s.contains('.') ? s.split('.').last : s;
    }

    return Card(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: _debugExpanded,
          onExpansionChanged: (v) => setState(() => _debugExpanded = v),
          title: Row(
            children: [
              Icon(Icons.bug_report_outlined, size: 16, color: Colors.grey.shade600),
              const SizedBox(width: 8),
              Text('Debug', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.grey.shade500)),
            ],
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      _miniButton(Icons.refresh, 'Refresh', () => service.refreshPermissions()),
                      _miniButton(Icons.key, 'Permissions', () => service.requestPermissions()),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('phone=${fmtPerm(service.phonePermission)}  mic=${fmtPerm(service.microphonePermission)}',
                    style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.grey.shade500)),
                  Text('API: ${service.lastApiStatusCode ?? '-'}  ${service.lastRequestDurationMs ?? '-'}ms',
                    style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.grey.shade500)),
                  if (service.lastApiError != null)
                    Text('Err: ${service.lastApiError}',
                      style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: Color(0xFFFF4D6A))),
                  Text('Resp: ${shortBody(service.lastApiResponseBody)}',
                    style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.grey.shade500)),
                  const SizedBox(height: 8),
                  Container(
                    height: 100,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      color: Colors.black.withOpacity(0.3),
                    ),
                    child: service.analysisLog.isEmpty
                        ? Center(child: Text('No events', style: TextStyle(color: Colors.grey.shade700, fontSize: 11)))
                        : ListView.builder(
                            itemCount: service.analysisLog.length,
                            padding: const EdgeInsets.all(6),
                            itemBuilder: (context, index) {
                              return Text(
                                service.analysisLog[index],
                                style: TextStyle(fontSize: 10, fontFamily: 'monospace', color: Colors.grey.shade500),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniButton(IconData icon, String label, VoidCallback onPressed) {
    return SizedBox(
      height: 30,
      child: TextButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 14),
        label: Text(label, style: const TextStyle(fontSize: 11)),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}

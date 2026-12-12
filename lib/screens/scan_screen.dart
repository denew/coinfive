import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/solana_address.dart';
import '../widgets/quick_check_sheet.dart';
import '../widgets/system_message_card.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
  );
  final TextEditingController _manualController = TextEditingController();

  bool _busy = false;
  bool _torchOn = false;
  String? _statusMessage;

  @override
  void dispose() {
    _scannerController.dispose();
    _manualController.dispose();
    super.dispose();
  }

  Future<void> _handleDetectedText(String raw, {required String source}) async {
    if (_busy) return;

    final parsed = SolanaAddressParser.extractAnyToken(raw);
    if (parsed == null) {
      if (mounted) {
        setState(() {
          _statusMessage = 'No Solana or 0x token address found in $source.';
        });
      }
      return;
    }

    final address = parsed.address;
    _manualController.text = address;
    setState(() {
      _busy = true;
      _statusMessage = parsed.isEvm
          ? 'Checking ${parsed.networkHint?.toUpperCase() ?? 'EVM'} $address'
          : 'Checking $address';
    });

    try {
      await _scannerController.stop();
      final token = await widget.appState.api.quickCheck(
        address,
        network: parsed.networkHint,
      );
      if (!mounted) return;
      await QuickCheckSheet.show(
        context,
        token: token,
        appState: widget.appState,
      );
      if (mounted) {
        setState(() {
          _statusMessage = null;
        });
        await _scannerController.start();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Lookup failed: $e';
        });
        await _scannerController.start();
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (mounted) {
        setState(() => _statusMessage = 'Clipboard is empty.');
      }
      return;
    }
    _manualController.text = text;
    await _handleDetectedText(text, source: 'clipboard');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Scan & Quick Check',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: _torchOn ? 'Turn flash off' : 'Turn flash on',
            icon: Icon(
              _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
              color: _torchOn ? p.accent : p.textPrimary,
            ),
            onPressed: () async {
              await _scannerController.toggleTorch();
              if (mounted) {
                setState(() => _torchOn = !_torchOn);
              }
            },
          ),
          IconButton(
            tooltip: 'Flip camera',
            icon: const Icon(Icons.cameraswitch_outlined),
            onPressed: () => _scannerController.switchCamera(),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Live QR Camera Viewfinder
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      MobileScanner(
                        controller: _scannerController,
                        onDetect: (capture) {
                          for (final barcode in capture.barcodes) {
                            final raw = barcode.rawValue;
                            if (raw != null && raw.isNotEmpty) {
                              _handleDetectedText(raw, source: 'QR code');
                              break;
                            }
                          }
                        },
                        errorBuilder: (context, error, _) {
                          return Container(
                            color: p.surface,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.videocam_off_outlined,
                                  size: 40,
                                  color: p.textMuted,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Camera unavailable in this environment',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: p.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Use Paste or type a Solana mint or 0x… address below.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),

                      // Framing reticle
                      IgnorePointer(
                        child: Center(
                          child: Container(
                            width: 220,
                            height: 220,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: p.accent.withValues(alpha: 0.85),
                                width: 2.5,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Top hint pill
                      Positioned(
                        top: 12,
                        left: 16,
                        right: 16,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.62),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'Point at a token QR code (Solana, BSC, Base, ETH, or DEX link)',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Busy / status pill
                      if (_busy || _statusMessage != null)
                        Positioned(
                          bottom: 12,
                          left: 16,
                          right: 16,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.78),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_busy) ...[
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: p.accent,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                ],
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      _statusMessage ?? 'Working…',
                                      style: SystemMessageCard.monoStyle(
                                        fontSize: 11.5,
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // Bottom Paste + full-key Iosevka Charon Mono input with tick button
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.border)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _pasteFromClipboard,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.accent,
                      side: BorderSide(color: p.border),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.content_paste_rounded, size: 18),
                    label: const Text(
                      'Paste Token Address from Clipboard',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _manualController,
                          style: SystemMessageCard.monoStyle(
                            fontSize: 10.5,
                            color: p.textPrimary,
                          ),
                          textInputAction: TextInputAction.search,
                          onSubmitted: (val) =>
                              _handleDetectedText(val, source: 'input'),
                          decoration: InputDecoration(
                            hintText:
                                'Paste Solana mint, 0x… address, or DEX URL…',
                            hintStyle: TextStyle(
                              fontSize: 12,
                              color: p.textMuted,
                            ),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 12,
                            ),
                            filled: true,
                            fillColor: p.bg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: p.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: p.border),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: FilledButton(
                          onPressed: _busy
                              ? null
                              : () => _handleDetectedText(
                                  _manualController.text,
                                  source: 'input',
                                ),
                          style: FilledButton.styleFrom(
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Tooltip(
                            message: 'Check mint',
                            child: Icon(Icons.check_rounded, size: 22),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

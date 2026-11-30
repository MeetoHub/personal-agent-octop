import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/enrollment.dart';
import '../../core/auth/native_auth.dart';
import '../../core/theme/octop_theme.dart';
import '../../widgets/glass.dart';

/// 设备激活页。流程：网页端生成一次性 code → Keystore 私钥签名 →
/// /api/app-keys/enroll 换长期 app_key。
class ActivationScreen extends StatefulWidget {
  const ActivationScreen({
    super.key,
    required this.initialEndpoint,
    required this.busy,
    required this.error,
    required this.hint,
    required this.onActivate,
  });

  final String initialEndpoint;
  final bool busy;
  final String? error;
  final String? hint;
  final void Function(String endpoint, String code, String deviceName)
      onActivate;

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  late final TextEditingController _endpoint =
      TextEditingController(text: widget.initialEndpoint);
  final _code = TextEditingController();
  final _deviceName = TextEditingController();
  bool _loadedDevice = false;

  @override
  void initState() {
    super.initState();
    NativeAuth.deviceInfo().then((info) {
      if (!mounted || _loadedDevice) return;
      _loadedDevice = true;
      if (_deviceName.text.trim().isEmpty) {
        _deviceName.text = info.name.isEmpty ? 'Android' : info.name;
      }
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _endpoint.dispose();
    _code.dispose();
    _deviceName.dispose();
    super.dispose();
  }

  void _applyInput(String raw) {
    final parsed = Enrollment.parsePaste(raw);
    if (parsed == null) {
      _code.text = raw;
      return;
    }
    _code.text = parsed.code;
    final base = parsed.baseUrl;
    if (base != null && base.trim().isNotEmpty) {
      _endpoint.text = base;
    }
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) return;
    _applyInput(text);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return ColoredBox(
      color: c.bgLayout,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
          child: Center(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
              decoration: BoxDecoration(
                color: c.bgElevated,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.borderPrimary),
              ),
              child: Column(
                children: [
                  Image.asset(
                    'assets/images/octop_mascot.png',
                    width: 48,
                    height: 48,
                    errorBuilder: (_, __, ___) => Icon(
                      Icons.auto_awesome,
                      size: 44,
                      color: c.brand,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '激活设备',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '在网页端生成本设备的激活码，粘贴到下方完成授权。',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: c.textTertiary),
                  ),
                  const SizedBox(height: 20),
                  _FieldBox(
                    child: _PlainField(
                      controller: _endpoint,
                      hint: 'NAS 地址（如 192.168.1.10:8089）',
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _FieldBox(
                    trailing: Pressable(
                      onTap: _paste,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        child: Text(
                          '粘贴',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: c.brand,
                          ),
                        ),
                      ),
                    ),
                    child: _PlainField(
                      controller: _code,
                      hint: '激活码 / 二维码 JSON',
                      onChanged: _applyInput,
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Pressable(
                    onTap: widget.busy ? null : _scan,
                    child: Container(
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.brand.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: c.brand.withValues(alpha: 0.32),
                        ),
                      ),
                      child: Text(
                        '扫描二维码',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: c.brand,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _FieldBox(
                    child: _PlainField(
                      controller: _deviceName,
                      hint: '设备名称（默认 Android）',
                      textInputAction: TextInputAction.done,
                    ),
                  ),
                  if (widget.error != null) ...[
                    const SizedBox(height: 14),
                    _Alert(text: widget.error!, color: c.danger),
                  ],
                  if (widget.hint != null) ...[
                    const SizedBox(height: 14),
                    _Alert(text: widget.hint!, color: c.info),
                  ],
                  const SizedBox(height: 20),
                  Pressable(
                    onTap: widget.busy
                        ? null
                        : () => widget.onActivate(
                              _endpoint.text,
                              _code.text,
                              _deviceName.text,
                            ),
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: widget.busy
                            ? c.brand.withValues(alpha: 0.5)
                            : c.brand,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        widget.busy ? '激活中…' : '激活',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: c.textInverse,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '设备私钥保存在系统 Keystore，不会上传。密钥失效时需要回到网页端重新授权。',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 19 / 13,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _scan() async {
    final raw = await showDialog<String>(
      context: context,
      barrierColor: Colors.black,
      builder: (context) => const _QrDialog(),
    );
    if (raw == null || raw.trim().isEmpty) return;
    _applyInput(raw);
  }

}

class _FieldBox extends StatelessWidget {
  const _FieldBox({required this.child, this.trailing});

  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: c.surfaceSunken,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.borderInput),
      ),
      child: Row(
        children: [
          Expanded(child: child),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class _PlainField extends StatelessWidget {
  const _PlainField({
    required this.controller,
    required this.hint,
    this.onChanged,
    this.keyboardType,
    this.textInputAction,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      style: TextStyle(fontSize: 14, color: c.textPrimary),
      cursorColor: c.brand,
      decoration: InputDecoration(
        isDense: true,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        hintText: hint,
        hintStyle: TextStyle(fontSize: 15, color: c.textPlaceholder),
        contentPadding: EdgeInsets.zero,
      ),
    );
  }
}

class _Alert extends StatelessWidget {
  const _Alert({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 13, height: 19 / 13, color: color),
      ),
    );
  }
}

class _QrDialog extends StatefulWidget {
  const _QrDialog();

  @override
  State<_QrDialog> createState() => _QrDialogState();
}

class _QrDialogState extends State<_QrDialog> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _handled = false;
  String? _hint;

  Future<void> _pickFromGallery() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final path = files.first.path;
    if (path == null || path.isEmpty) return;
    try {
      final capture = await _controller.analyzeImage(path);
      for (final barcode in capture?.barcodes ?? const <Barcode>[]) {
        final raw = barcode.rawValue;
        if (raw != null && raw.trim().isNotEmpty) {
          _handled = true;
          if (mounted) Navigator.of(context).pop(raw);
          return;
        }
      }
      if (mounted) setState(() => _hint = '这张图里没识别到二维码');
    } catch (_) {
      if (mounted) setState(() => _hint = '图片识别失败，换一张或直接粘贴激活码');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              if (_handled) return;
              for (final barcode in capture.barcodes) {
                final raw = barcode.rawValue;
                if (raw != null && raw.trim().isNotEmpty) {
                  _handled = true;
                  Navigator.of(context).pop(raw);
                  return;
                }
              }
            },
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  '相机不可用：$error\n可以先返回粘贴激活码。',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 2),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 46,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '把激活二维码放进框内',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                if (_hint != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _hint!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextButton(
                  onPressed: _pickFromGallery,
                  child: const Text(
                    '从相册选图',
                    style: TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 8,
            child: IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

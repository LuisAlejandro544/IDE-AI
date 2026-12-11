// Pantalla 5 `SettingsScreen`: Bóveda segura para configurar la API Key propia del usuario,
// proveedor/modelo de AI, URL base opcional y preferencias ergonómicas del editor móvil.

import 'package:material_ui/material_ui.dart';
import '../models/ide_models.dart';
import '../services/ide_controller.dart';
import '../src/rust/api/models.dart';
import '../theme/apothecary_theme.dart';

class SettingsScreen extends StatefulWidget {
  final IdeController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AiProviderKind _provider;
  late TextEditingController _apiKeyController;
  late TextEditingController _modelController;
  late TextEditingController _baseUrlController;
  late EditorPreferences _prefs;
  bool _obscureKey = true;
  bool _savedFeedback = false;

  @override
  void initState() {
    super.initState();
    final ai = widget.controller.aiSettings;
    _provider = ai.provider;
    _apiKeyController = TextEditingController(text: ai.apiKey);
    _modelController = TextEditingController(text: ai.model);
    _baseUrlController = TextEditingController(text: ai.baseUrl);
    _prefs = widget.controller.editorPrefs;
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _modelController.dispose();
    _baseUrlController.dispose();
    super.dispose();
  }

  void _switchProvider(AiProviderKind kind) {
    setState(() {
      _provider = kind;
      final currentModel = _modelController.text.trim().toLowerCase();
      final currentUrl = _baseUrlController.text.trim().toLowerCase();

      final isDefaultOrEmptyModel = currentModel.isEmpty ||
          currentModel.contains('gemini') ||
          currentModel.contains('gpt-') ||
          currentModel.contains('minimax-m3') ||
          currentModel.contains('deepseek') ||
          currentModel.contains('qwen3-coder');

      final isKnownProviderUrl = currentUrl.isEmpty ||
          currentUrl.contains('googleapis.com') ||
          currentUrl.contains('api.openai.com') ||
          currentUrl.contains('integrate.api.nvidia.com');

      if (isDefaultOrEmptyModel) {
        _modelController.text = UserAiSettings.defaultModelFor(kind);
      }
      if (isKnownProviderUrl) {
        _baseUrlController.text = UserAiSettings.defaultBaseUrlFor(kind);
      }
    });
  }

  Future<void> _saveAll() async {
    await widget.controller.saveAiSettings(
      UserAiSettings(
        provider: _provider,
        apiKey: _apiKeyController.text.trim(),
        model: _modelController.text.trim(),
        baseUrl: _baseUrlController.text.trim(),
        reasoningEffort: widget.controller.aiSettings.reasoningEffort,
      ),
    );
    await widget.controller.saveEditorPreferences(_prefs);

    if (mounted) {
      setState(() => _savedFeedback = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: ApothecaryColors.emerald,
          content: Text(
            'Configuración y API Key guardadas de forma segura en el dispositivo.',
            style: TextStyle(
              color: ApothecaryColors.bgCanvas,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _savedFeedback = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const nimPresets = [
      'minimaxai/minimax-m3.1-flash',
      'deepseek-ai/deepseek-v3.2',
      'qwen/qwen3-coder-480b-a35b-instruct',
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ajustes y API Key'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ApothecaryColors.bgPanel,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ApothecaryColors.amber),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_rounded, color: ApothecaryColors.amber),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Tu API Key se guarda cifrada únicamente en tu teléfono. '
                    'Las peticiones se envían directo al proveedor AI elegido y el consumo corre bajo tu propia cuenta.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: ApothecaryColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Proveedor de Inteligencia Artificial',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _ProviderCard(
                  title: 'Gemini API',
                  subtitle: 'Clave de AI Studio',
                  selected: _provider == AiProviderKind.geminiRest,
                  accent: ApothecaryColors.amber,
                  onTap: () => _switchProvider(AiProviderKind.geminiRest),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ProviderCard(
                  title: 'OpenAI / Compatible',
                  subtitle: 'OpenAI, Groq, DeepSeek...',
                  selected: _provider == AiProviderKind.openAiCompatible,
                  accent: ApothecaryColors.emerald,
                  onTap: () => _switchProvider(AiProviderKind.openAiCompatible),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _ProviderCard(
            title: 'NVIDIA NIM (Catálogo Debug)',
            subtitle:
                'Ideal para pruebas sin límites estrictos · minimaxai/minimax-m3.1-flash',
            selected: _provider == AiProviderKind.nvidiaNim,
            accent: ApothecaryColors.honey,
            onTap: () => _switchProvider(AiProviderKind.nvidiaNim),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _apiKeyController,
            obscureText: _obscureKey,
            decoration: InputDecoration(
              labelText: 'Tu API Key Personal',
              hintText: _provider == AiProviderKind.geminiRest
                  ? 'AIza...'
                  : (_provider == AiProviderKind.nvidiaNim
                      ? 'nvapi-...'
                      : 'sk-...'),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscureKey = !_obscureKey),
                icon: Icon(
                  _obscureKey ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                  color: ApothecaryColors.textSecondary,
                ),
              ),
            ),
          ),
          if (_provider == AiProviderKind.nvidiaNim) ...[
            const SizedBox(height: 8),
            const Text(
              'Usa tu API Key de build.nvidia.com (empieza por nvapi-...). '
              'Puedes ajustar el nivel de razonamiento directo desde el chat de AI Studio.',
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: ApothecaryColors.honey,
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _modelController,
            decoration: InputDecoration(
              labelText: 'Modelo AI',
              hintText: _provider == AiProviderKind.nvidiaNim
                  ? 'Ej: minimaxai/minimax-m3.1-flash'
                  : 'Ej: gemini-2.5-flash o gpt-4o-mini',
            ),
          ),
          if (_provider == AiProviderKind.nvidiaNim) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: nimPresets.map((preset) {
                final isSelected = _modelController.text.trim() == preset;
                return OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    foregroundColor: isSelected
                        ? ApothecaryColors.honey
                        : ApothecaryColors.textSecondary,
                    side: BorderSide(
                      color: isSelected
                          ? ApothecaryColors.honey
                          : ApothecaryColors.borderHairline,
                    ),
                  ),
                  onPressed: () {
                    setState(() {
                      _modelController.text = preset;
                    });
                  },
                  child: Text(
                    preset,
                    style: ApothecaryTheme.monoStyle(fontSize: 11),
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _baseUrlController,
            decoration: InputDecoration(
              labelText: 'URL Base del Endpoint',
              hintText: UserAiSettings.defaultBaseUrlFor(_provider),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Preferencias del Editor Móvil',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: ApothecaryColors.bgPanel,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ApothecaryColors.borderHairline),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Tamaño de fuente'),
                    Text(
                      '${_prefs.fontSize.round()} px',
                      style: const TextStyle(
                        color: ApothecaryColors.amber,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: _prefs.fontSize,
                  min: 11,
                  max: 20,
                  divisions: 9,
                  activeColor: ApothecaryColors.amber,
                  inactiveColor: ApothecaryColors.bgElevated,
                  onChanged: (v) =>
                      setState(() => _prefs = _prefs.copyWith(fontSize: v)),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: ApothecaryColors.emerald,
                  title: const Text('Guardado automático al editar'),
                  value: _prefs.autoSave,
                  onChanged: (v) =>
                      setState(() => _prefs = _prefs.copyWith(autoSave: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: ApothecaryColors.emerald,
                  title: const Text('Ajuste de línea automático'),
                  value: _prefs.wordWrap,
                  onChanged: (v) =>
                      setState(() => _prefs = _prefs.copyWith(wordWrap: v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _savedFeedback
                  ? ApothecaryColors.emerald
                  : ApothecaryColors.amber,
            ),
            onPressed: _saveAll,
            icon: Icon(
              _savedFeedback ? Icons.check_rounded : Icons.save_rounded,
            ),
            label: Text(
              _savedFeedback ? 'Guardado en Bóveda' : 'Guardar Configuración',
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _ProviderCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _ProviderCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? ApothecaryColors.bgElevated : ApothecaryColors.bgPanel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accent : ApothecaryColors.borderHairline,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected ? accent : ApothecaryColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 12,
                color: ApothecaryColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

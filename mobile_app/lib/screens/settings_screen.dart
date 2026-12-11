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
      if (kind == AiProviderKind.geminiRest) {
        if (_modelController.text.contains('gpt') ||
            _modelController.text.trim().isEmpty) {
          _modelController.text = 'gemini-2.5-flash';
        }
        if (_baseUrlController.text.contains('openai') ||
            _baseUrlController.text.trim().isEmpty) {
          _baseUrlController.text =
              'https://generativelanguage.googleapis.com';
        }
      } else {
        if (_modelController.text.contains('gemini') ||
            _modelController.text.trim().isEmpty) {
          _modelController.text = 'gpt-4o-mini';
        }
        if (_baseUrlController.text.contains('googleapis') ||
            _baseUrlController.text.trim().isEmpty) {
          _baseUrlController.text = 'https://api.openai.com/v1';
        }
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
          const SizedBox(height: 16),
          TextField(
            controller: _apiKeyController,
            obscureText: _obscureKey,
            decoration: InputDecoration(
              labelText: 'Tu API Key Personal',
              hintText: _provider == AiProviderKind.geminiRest
                  ? 'AIza...'
                  : 'sk-...',
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscureKey = !_obscureKey),
                icon: Icon(
                  _obscureKey ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                  color: ApothecaryColors.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _modelController,
            decoration: const InputDecoration(
              labelText: 'Modelo AI',
              hintText: 'Ej: gemini-2.5-flash o gpt-4o-mini',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _baseUrlController,
            decoration: const InputDecoration(
              labelText: 'URL Base del Endpoint',
              hintText: 'https://generativelanguage.googleapis.com',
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

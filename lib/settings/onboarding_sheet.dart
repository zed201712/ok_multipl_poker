import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:ok_multipl_poker/settings/avatar_selection_screen.dart';
import 'package:provider/provider.dart';

import '../style/design_system.dart';
import '../style/my_button.dart';
import '../style/palette.dart';
import 'settings.dart';

class OnboardingSheet extends StatefulWidget {
  const OnboardingSheet({super.key});

  @override
  State<OnboardingSheet> createState() => _OnboardingSheetState();
}

class _OnboardingSheetState extends State<OnboardingSheet> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsController>();
    _nameController = TextEditingController(text: settings.playerName.value);
    _setupLanguage();
  }

  void _setupLanguage() async {
    final settingsController = context.read<SettingsController>();
    await settingsController.initializationFinished;
    if (!mounted) return;
    settingsController.setLanguage(context, settingsController.currentLocale.value);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final palette = context.read<Palette>();
    final theme = Theme.of(context);

    return ValueListenableBuilder<Locale>(
      valueListenable: settings.currentLocale,
      builder: (context, locale, child) {
        return PopScope(
          canPop: false, // Prevent dismissing without completing
          child: Container(
            padding: const EdgeInsets.all(DesignSystem.xl),
            decoration: BoxDecoration(
              color: palette.backgroundSettings,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'welcome'.tr(),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: DesignSystem.xl),

                  // Avatar Selection
                  Center(
                    child: InkWell(
                      onTap: () {
                        Navigator.of(context).push(
                            MaterialPageRoute(builder: (context) => const AvatarSelectionScreen())
                        );
                      },
                      child: Column(
                        children: [
                          ValueListenableBuilder<int>(
                            valueListenable: settings.playerAvatarNumber,
                            builder: (context, number, _) {
                              return Container(
                                width: 100,
                                height: 100,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 3),
                                  image: DecorationImage(
                                    image: AssetImage(settings.currentAvatarPath),
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: DesignSystem.s),
                          Text('tap_to_change_avatar'.tr()),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: DesignSystem.l),

                  // Name Input
                  TextField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      labelText: 'your_name'.tr(),
                      labelStyle: TextStyle(color: theme.colorScheme.onSurface),
                      border: const OutlineInputBorder(),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                    onChanged: (value) {
                      settings.setPlayerName(value);
                    },
                  ),

                  const SizedBox(height: DesignSystem.xxl),

                  // Let's Play Button
                  MyButton(
                    onPressed: () {
                      settings.setHasCompletedOnboarding(true);
                      Navigator.of(context).pop();
                    },
                    child: Text("lets_play".tr()),
                  ),
                  const SizedBox(height: DesignSystem.l),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

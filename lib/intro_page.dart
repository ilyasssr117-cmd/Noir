import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'design_tokens.dart';
import 'services/storage_service.dart';
import 'widgets/glass.dart';
import 'widgets/noir_logo.dart';

/// First-run intro + age confirmation (idea parity).
class IntroGate extends StatelessWidget {
  const IntroGate({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return ListenableBuilder(listenable: store, builder: (_, __) {
      if (store.ageConfirmed && store.introSeen) return child;
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Container(
          decoration: const BoxDecoration(gradient: NoirBrand.heroWash),
          child: SafeArea(child: Padding(
            padding: EdgeInsets.all(context.hMargin),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const NoirLogo(size: 110),
              const SizedBox(height: Gaps.xl),
              Text('NOIR', style: AppText.display.copyWith(fontSize: 44)),
              const SizedBox(height: Gaps.sm),
              Text('Everything. One place.', style: AppText.body, textAlign: TextAlign.center),
              const SizedBox(height: Gaps.xxl),
              GlassSurface(borderRadius: Radii.card, padding: const EdgeInsets.all(Gaps.lg),
                child: Column(children: [
                  Text('Adults only', style: AppText.headline),
                  const SizedBox(height: Gaps.sm),
                  Text('By continuing you confirm you are 18 or older.',
                      style: AppText.body, textAlign: TextAlign.center),
                  const SizedBox(height: Gaps.lg),
                  CupertinoButton(
                    color: AppColors.accentStrong,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    onPressed: () { store.setAgeConfirmed(); store.setIntroSeen(); },
                    child: const Text('I am 18+ — Enter',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                ])),
            ]),
          )),
        ),
      );
    });
  }
}

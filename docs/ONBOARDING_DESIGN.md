# Onboarding design

Source: the supplied Onboarding swaram updated.fig, exported 31 December 2026.

The four source frames are 402 × 874. The screen order is 1:1535, 1:1677,
1:1601 and 1:1744. Assets in apps/mobile/assets/images/onboarding are artwork
exports from those frames. Headings, navigation, indicators and CTA are Flutter
widgets. DM Serif Text is bundled with its OFL licence.

The original _SpeechWave implementation is retained, including its four-second
loop and reduced-motion behavior. The static waveform in frame 1:1544 is omitted
from the exported artwork and replaced by the live Flutter wave at that position.

The Figma draft has three progress segments on a four-screen flow. The app uses
four segments and dots so the displayed position matches the actual flow.

Run flutter test tool/onboarding_preview_test.dart from apps/mobile to render
the actual widgets into build/onboarding-previews. Navigation and reduced motion
are covered by test/svaram_core_test.dart. On smaller viewports the composition
scales proportionally within the system safe area, preserving the artwork.

// Melyik eszközön fut az app (telefon, böngésző vagy asztali gép).
import 'package:flutter/foundation.dart';

/// Windows, macOS vagy Linux asztali alkalmazás (nem böngésző).
bool get isDesktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux);

/// Ilyen széles ablaktól oldalsávos a navigáció és kétoszlopos a lap nézet.
const double kWideLayout = 840;

/// Lapnézet: ilyen széles ablaktól a táblázat a fotó mellett, oldalt látszik.
const double kSheetSplitLayout = 1000;

/// Olvasható tartalomszélesség nagy képernyőn (listák, statisztika, beállítások).
const double kReadableWidth = 880;

/// Ige a felületi szövegekhez: asztali gépen egérrel kattintunk, telefonon koppintunk.
String get tapVerb => isDesktop ? 'Kattints' : 'Koppints';
String get tapNoun => isDesktop ? 'kattintással' : 'koppintással';

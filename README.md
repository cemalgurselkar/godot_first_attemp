# game_1_prototype

Godot 4.6 ile öğrenme amaçlı yapılmış ilk 3D birinci şahıs nişancı (FPS) prototipi. Amaç, bir oyun projesini modüler scriptler ve sahne yapısıyla kurmayı deneyimlemek; bu yüzden kodlar küçük ve görev odaklı parçalara ayrıldı.

## Ekran Görüntüsü

![Oyun Ekran Görüntüsü](img.png)

> Resmi proje kök klasörüne `screenshot.png` adıyla koyabilirsin.

## Özellikler

- **Oyuncu:** WASD hareketi, Shift ile sprint, Space ile zıplama, fare ile bakış.
- **Silahlar:** Pistol, Assault Rifle, Shotgun ve Sniper Rifle; 1-4 tuşlarıyla yumuşak geçiş.
- **Savaş mekanikleri:** Şarjör ve R ile reload, geri tepme, yürüme/fare sway efekti, ateş muzzle flash'ı ve isabet kıvılcımı.
- **Dürbün:** Sniper Rifle seçiliyken sağ tık ile FOV zoom ve dürbün katmanı.
- **Botlar:** Devriye (wander), oyuncuyu fark edince takip, görüş hattı/8m içinde ateş, basit yürüyüş animasyonu.
- **Can sistemi:** Modüler `HealthComponent`; botlarda kırmızı hit flash, oyuncuda ekran kenarı hasar efekti.
- **HUD:** Can, silah, mermi, dürbün durumu ve skor (`Skor: X`).
- **Skor:** Öldürülen her bot için +1 puan; oyuncu ölünce sahne yeniden başlar.
- Hafif efektler (gölgesiz ışık, küçük mesh'ler); 4GB VRAM dostu, ağır parçacık kullanılmadı.

## Kontroller

| Tuş | İşlev |
| --- | --- |
| W / A / S / D | Hareket |
| Shift | Sprint |
| Space | Zıplama |
| Fare | Bakış |
| Sol Tık | Ateş |
| Sağ Tık | Dürbün (Sniper Rifle) |
| 1 - 4 | Silah değiştir |
| R | Reload |
| Esc | Fare imlecini göster / yakala |

## Proje Yapısı

```
src/
  player_controller.gd   Oyuncu hareketi, bakış, skor ve ölüm sonrası yeniden başlatma
  weapon_manager.gd      Silahlar, mermi/reload, dürbün, geri tepme, ateş ve hasar
  health_component.gd    Can, hasar, iyileştirme, health_changed ve died sinyalleri
  bot.gd                 Devriye, takip, ateş, yürüyüş animasyonu, hit flash
  hud.gd                 Can/silah/mermi/skor göstergesi, crosshair ve efektler
scenes/
  main_arena.tscn        Ana arena ve bot yerleşimi
  player.tscn            Oyuncu, HUD, silah tutucu ve HealthComponent
  bot.tscn               Bot gövdesi, model, silah ve HealthComponent
assets/
  weapons/               Silah .glb modelleri
  characters/            Bot karakter modeli
  maps/                  Arena haritası
  pickups/               Toplama eşyaları
```

## Çalıştırma

1. Projeyi Godot 4.6 ile aç.
2. `scenes/main_arena.tscn` sahnesini çalıştır (F5).

**NOTE: Blender ve godot kodları, opencode tarafından yapılmıştır.**
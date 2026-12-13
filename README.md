# Nöbetçi: gece alarmlarını ayıklayan kapı

| Vaka kartı | |
|---|---|
| **Problem** | Nöbetçi mühendisin telefonu gece boyu çalıyor. Alarmların çoğu gürültü, birkaçı gerçek olay. |
| **İyileşen parametre** | Çağrı sayısı (adet / nöbet) |
| **Bozulan parametre** | Kaçan gerçek olay (%) ve ilk çağrının gecikmesi (dk) |
| **Çelişki** | Eşiği yükseltince telefon susuyor, ama `warning` etiketli gerçek olaylar da susuyor. |
| **TRIZ** | **Koşula göre ayırma**, #24 Aracı ve #5 Birleştirme |
| **Jev karar noktası** | Alarm telefona gitmeden hemen önce: "Şimdi ne yapılmalı?" |
| **Seçenekler** | Şimdi uyandır · Sabaha bilet aç · Sustur · Hiçbiri |

## Öncesi / sonrası

<!-- olcum:basla -->
| Politika | Çağrı / nöbet | Gürültü çağrısı | Kaçan gerçek olay | İlk çağrı gecikmesi | En uzun sessizlik | Jev kararı (medyan) |
| --- | --- | --- | --- | --- | --- | --- |
| Öncesi: her alarm çağrı | 32,6 (27–35) | 23,2 (21–25) | %0,0 (0/22) | 0,0 dk | 63,0 dk | — |
| Uzlaşma: yalnız critical | 12,6 (11–14) | 10,2 (8–12) | %59,1 (13/22) | 9,8 dk | 147,6 dk | — |
| Yalnız birleştirme | 18,4 (17–19) | 14,0 (14–14) | %0,0 (0/22) | 0,0 dk | 66,4 dk | — |
| Sonrası: birleştirme + Jev | 4,8 (3–6) | 0,4 (0–1) | %0,0 (0/22) | 0,0 dk | 194,6 dk | 234,2 ms |

5 koşu, tohumlar 1, 2, 3, 4, 5; her politika aynı alarm akışını gördü. Parantez içi en az–en çok. Model: `typesafe/jev-1.14`. Jev'in karar veremeyip insana bıraktığı alarm: 2.
<!-- olcum:bitti -->

## Çalıştırma

```bash
export OPENROUTER_API_KEY=...       # PowerShell: $env:OPENROUTER_API_KEY = "..."
ruby nobetci.rb                     # Ruby 3.4 yeterli, gem kurulmaz
```

## Yapamadıklarım

- Gerçek şirket verisi yok; 29 senaryo ve doğru cevapları elle yazıldı.
- Eksik ya da yanıltıcı bağlam denenmedi; sıfır kaçırma gerçek hayat için garanti değil.
- Mühendisin yorgunluğu modellenmedi, gerçek bir çağrı sistemine bağlanmadı.
- %50 sınırındaki kararlar koşudan koşuya değişebiliyor. [Ayrıntılar](#sınırların-ayrıntısı)

## Çözüm nasıl çalışıyor?

1. **Birleştirme (#5):** Aynı servis ve kontrolden 30 dakika içinde gelen tekrarlar tek kayıtta toplanır. Telefon bir kez çaldıysa tekrarları çalmaz.
2. **Aracı (#24):** Alarm ile mühendis arasına Jev girer. Seviye etiketine değil, mesaja ve bağlama bakar.
3. **Koşula göre ayırma:** Sistem iki zıt özelliği birden taşır. Alarm acilse gürültülü, değilse sessizdir. Susturulan alarm tekrar ederse yeni bilgiyle yeniden sorulur, böylece büyüyen olay sessiz kalmaz.

Eşiği ayarlamak çelişkiyi çözmez, yalnızca iki zarar arasında yer değiştirir. Tablodaki "yalnız critical" satırı bunu gösterir. "Yalnız birleştirme" satırı ise Jev'in katkısını birleştirmeninkinden ayırmak için var.

**Jev karar veremezse:** "Hiçbiri" derse, cevap vermezse, en yüksek olasılık %50'nin altındaysa ya da ağ hatası olursa program yerine seçim yapmaz. Alarm eskisi gibi insana gider ve ekranda nedeni yazar.

**Ölçüm nasıl yapılıyor?** Her tohum 23:00–07:00 arası bir gece üretir: 3–5 gerçek olay ve 14 diğer alarm. Bütün politikalar aynı geceleri görür. Rastgelelik yalnızca hangi alarmın saat kaçta çalacağını belirler. Doğru cevaplar Jev'e gönderilmez. Ağ hatası olan ölçüm tabloya yazılmaz. Jev'li ölçüm yapıldığında ham sonuçlar `olcum/sonuc.json` içindedir.

## Oyun

`oyna` modunda sen ve Jev aynı alarma aynı anda karar verirsiniz. Jev'in cevabı sen seçene kadar gizlidir.

| Hata | Ceza |
|---|---|
| Gerçek olayı kaçırmak | 5 |
| Boşuna uyandırmak ("Hiçbiri" de telefonu çaldırır) | 2 |
| Bilet ile susturmayı karıştırmak | 1 |

Rozetler: Gece Bekçisi, Uyku Koruyucu, Kusursuz Nöbet.

## Bütün komutlar

```bash
ruby nobetci.rb                     # bir geceyi canlı oynat
ruby nobetci.rb oyna                # nöbetçi sensin, rakibin Jev
ruby nobetci.rb sor "Disk %95 dolu, 10 dakikada dolacak"
ruby nobetci.rb olc --yaz           # 5 koşuluk ölçüm, baştaki tabloyu günceller
rake test                           # ağsız testler
```

Her kararın süresi ekranda ms olarak yazar. Süre istemcide ölçülür ve ağ gidiş dönüşünü içerir.

## Sınırların ayrıntısı

- Gerçek bir şirketin alarm kayıtları yok. 29 senaryo ve doğru cevapları elle yazıldı; sonuçlar yalnızca bu simülasyon için geçerli.
- Doğru cevapları ikinci bir kişi kontrol etmedi. "Sabaha bilet" ile "Sustur" arasındaki sınır tartışılabilir.
- Mühendisin yorgunluğu modellenmedi. "Öncesi" satırındaki %0 kaçırma, gecede ortalama 33 çağrının hepsine bakıldığını varsayar.
- Aynı servisin aynı kontrolünde üst üste binen iki ayrı olayı ayırt etmiyor; ikisi tek kayıtta birleşir.
- 22 olayda sıfır kaçırma, gerçek hayatta da kaçmayacağı anlamına gelmez. Senaryolardaki bağlam notları açık yazılmış; eksik ya da yanıltıcı bağlam denenmedi.
- Kararlar tam kararlı değil. E-posta kotası alarmı %50 sınırına yakın; aynı gece tekrar oynatılınca bazen telefonu çaldırıyor, bazen çaldırmıyor.
- Karar süresi genelde 200–400 ms, ama tabloya girmeyen denemelerde 3 saniyeyi geçen iki karar görüldü. Nedeni araştırılmadı.
- PagerDuty gibi gerçek bir çağrı sistemine bağlı değil.

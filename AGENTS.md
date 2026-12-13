# AGENTS.md

Gece nöbetindeki mühendise giden alarmları Jev ile ayıklayan Ruby CLI. Tek vaka, tek çelişki:
**çağrı sayısı ↔ kaçan gerçek olay**. Genel amaçlı bir TRIZ aracına dönüştürmeyin.
`CLAUDE.md` bu dosyaya sembolik bağdır.

## Komutlar
- `ruby nobetci.rb` canlı gece, `oyna` oyun, `sor "metin"` tek alarm, `olc --yaz` ölçüm
- `rake test` testler (ağ ve anahtar gerekmez)

## Yapı
- `data/secenekler.yml` Jev'e sorulan soru ve seçenekler, `data/senaryolar.yml` alarmlar
- `lib/nobetci/decision_client.rb` Net::HTTP istemcisi, `triage.rb` karar noktası
- `lib/nobetci/policies.rb` öncesi, uzlaşma ve sonrası; `metrics.rb`, `benchmark.rb` ölçüm
- `lib/nobetci/score_card.rb` oyun cezaları, `cli.rb` komutlar

## Kurallar
1. Anahtar yalnızca `ENV.fetch("OPENROUTER_API_KEY")` ile okunur; koda, teste ve git'e yazılmaz.
2. Olasılıklar yalnızca Jev'den gelir. `Random` yalnızca alarm saatlerini ve sırasını belirler.
3. "Hiçbiri", ret, düşük olasılık ve ağ hatasında program karar uydurmaz; alarm insana gider.
4. `dogru` etiketi Jev'e gönderilmez. Senaryo ve eşik, ölçüm sonucuna bakılarak değiştirilmez.
5. Ölçüm tablosu elle yazılmaz; `olc --yaz` üretir. Hatalı koşu yazılmaz.
6. Monkey patch ve `method_missing` yasaktır. Yalnızca standart kütüphane ve Minitest kullanılır.
7. Davranış değişikliği testle gelir; testler ağa çıkmaz.

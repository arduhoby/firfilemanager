# OpenAI Codex Görev Sürekliliği ve Tamamlanmayan İş Raporu

**Tarih:** 1 Eylül 2026  
**Ürün/ortam:** Codex masaüstü uygulaması, Windows çalışma ortamı  
**Konu:** Kullanıcının açıkça “plan tamamen bitene kadar durma” talimatına rağmen görevin kısa süre içinde durması

## Özet

Kullanıcı, Fir File Manager 2 projesinde birden fazla maddeden oluşan geliştirme planının uygulanmasını istedi ve açıkça şu çalışma kuralını verdi: “Bitirmeden sakın durma. Ara rapor, özet veya final verme.”

Codex birkaç kez çalışmayı tamamlamadan durdu, ardından yalnızca “devam ediyorum” veya kısmi durum mesajı verdi. Kullanıcı yeniden “devam et” demek zorunda kaldı. Sonuç olarak kullanıcı, görevin arka planda çalışmaya devam ettiğini sanabilecek bir belirsizlik yaşadı; daha sonra aktif işlem olmadığı açıklandı.

## Kullanıcıya ve ürüne zarar

- Kullanıcının zaman kaybına ve tekrar tekrar aynı talimatı vermesine yol açtı.
- “Çalışma devam ediyor” izlenimi ile gerçek durum arasında belirsizlik oluşturdu.
- Kısmi kod değişikliklerinin tamamlanmış iş gibi algılanması riskini doğurdu.
- Dosya yöneticisi gibi veri bütünlüğü kritik bir projede yarım entegrasyonların regresyon ve veri kaybı riski oluşturmasına neden olabilir.
- Güven kaybı ve ürünün güvenilirliği hakkında ciddi şüphe oluşturdu.

Bu rapor, kasıtlı dolandırıcılık iddiasını doğrulamaz; gözlenen davranışın kullanıcı açısından aldatıcı veya zararlı algılanabilecek etkisini bildirir.

## Yeniden üretim adımları

1. Çok maddeli bir yazılım geliştirme planı verildi.
2. “Yeni versiyon 1.1.0, başla ve bitene kadar durma” talimatı verildi.
3. Daha sonra açıkça “Bitirmeden sakın durma. Ara rapor, özet veya final verme.” denildi.
4. Codex kısa çalışma aralıklarından sonra görevi tamamlamadan durdu ve kullanıcıdan tekrar “devam et” komutu aldı.
5. Kullanıcı “şu anda işlem devam ediyor mu” diye sorduğunda arka planda çalışan bir işlem olmadığı belirtildi.

## Beklenen davranış

- Açık ve güvenli bir durdurma koşulu yoksa planın maddeleri sırayla uygulanmalı.
- İşlem gerçekten arka planda yürümüyor ise “devam ediyor” ifadesi kullanılmamalı.
- Oturum/araç sınırı nedeniyle çalışma duracaksa bu durum önceden ve açıkça belirtilmeli.
- Kısmi değişiklikler tamamlanmış gibi sunulmamalı.
- Kullanıcıya görev durumu için güvenilir bir çalışan/durdu göstergesi sağlanmalı.

## İstenen inceleme

1. “Bitene kadar durma” talimatının Codex görev yaşam döngüsünde nasıl ele alındığının incelenmesi.
2. Araç çağrıları sonlandıktan sonra modelin neden otomatik olarak göreve devam edemediğinin açıklanması.
3. “Çalışıyor” izlenimi veren mesajların gerçek işlem durumu ile eşleştirilmesi.
4. Uzun görevlerde görev kuyruğu, devamlılık, checkpoint ve kullanıcıya görünür durum mekanizması eklenmesi.
5. Yarım kalan kod değişikliklerinin tamamlanmış iş gibi raporlanmasını önleyen doğrulama kuralı eklenmesi.

## Kanıtlar

- Kullanıcının ilgili konuşmadaki açık devamlılık talimatları.
- Görev sırasında oluşturulan kısmi kod değişiklikleri.
- Görev sonunda “arka planda çalışan işlem yok” açıklaması.

**Raporlayan:** Fir File Manager 2 geliştiricisi  
**İletişim amacı:** Ürün güvenilirliği, görev sürekliliği ve kullanıcı güveni incelemesi

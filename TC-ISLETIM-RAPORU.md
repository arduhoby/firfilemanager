# TC & Fork Motor Raporu v2 — Kod Düzeyinde İşletim Mimarisi
## Kopyalama / Taşıma / Overwrite / Silme / Wipe / Sıkıştırma / Senkronizasyon

**v1 değişikliği:** Bu rapor, davranışsal v1 raporunun yerine geçer. TC tarafı kanıt temelli
davranış spesifikasyonu (pseudocode benim tarafımdan temiz-oda yazımıdır), DC fork tarafı
**gerçek kaynak koddur** (GPL v2, Double Commander — alıntı lisans uyumludur).

**Kanıt etiketleri:** `[S]` TOTALCMD64.EXE string · `[H]` HISTORY.TXT satır · `[I]` canlı wincmd.ini · `[B]` DLL · `[K]` davranışsal gözlem · `src\...:satır` fork kodu

---

## 0. MİMARİ GENEL BAKIŞ

### 0.1 TC'nin gözlendiği katmanlar (clean-room şema)
```
F5/F6/F8/Alt+F5  →  Diyalog (sayım + çakışma)  →  İş ipliği (kopya|sil motoru)
                                                   │
                      Windows API motoru (CopyFileExW)  veya  TC blok motoru (CopyBlockSize*)
                                                   │
                            Hedef: NTFS | FAT | Ağ (UNC) | WCX (arşiv) | WFX (FTP/WebDAV)
```
Kanıtlı TC ayarları: `CopyBlockSize` / `CopyBlockSizeOther` / `CopyHugeBlockSize*` /
`CopyDefaultMethod` / `VerifyCopy` / `AlwaysCopyInBackground` / `&Queue` `[S]`.

### 0.2 Fork'un katmanları (gerçek kod)
```
fcopymovedlg / fdeleteconfirm / fsyncdirsdlg           (UI)
   └→ uoperationsmanager.pas   → kuyruk + İşlemler penceresi (fFileOpDlg/fviewoperations)
        └→ TFileSourceOperation = iplik (TThread)      (durum makinesi)
             ├─ Initialize  : sayım (TFileTree + TotalFiles/TotalBytes)
             ├─ MainExecute : TFileSystemOperationHelper.ProcessTree  (gerçek döngü)
             └─ Finalize    : reload, istatistik
                  └→ dosya kaynağı başına motor: filesystem / wfxplugin(FTP) / wcxarchive(zip)
```

### 0.3 İşlem durum makinesi — `src\filesources\ufilesourceoperation.pas:33`
```pascal
TFileSourceOperationState =
 (fsosNotStarted,            // Start bekliyor (kuyruğa alma)
  fsosStarting, fsosRunning,
  fsosPausing, fsosPaused,   // Duraklat komutu anında kesilir:
  fsosWaitingForFeedback,    // kullanıcı diyaloğu bekleniyor
  fsosWaitingForConnection,  // WFX: boş FTP bağlantısı bekleniyor
  fsosStopping);
```
`Execute` gövdesi (`ufilesourceoperation.pas:559-633`) — her şey bu iskeletin içinde:
```pascal
procedure TFileSourceOperation.Execute;      // TThread.Execute — iplik başlar
begin
  FOperationResult := fsorAborted;
  try
    DoPauseIfNeeded([fsosNotStarted, fsosPaused]);   // kuyruk: başlama emri bekle
    CheckOperationState;                             // beklerken iptal edildi mi?
    if FNeedsConnection then
      while True do begin
        FConnection := GetConnection;
        if Assigned(FConnection) then break;
        UpdateState(fsosWaitingForConnection);       // WFX havuz doluysa burada bekler
        if DoWaitForConnection = wrTimeout then break;
        CheckOperationState;                         // beklerken pause/stop serbest
      end;
    UpdateState(fsosStarting);  ElevateAction := FElevate;
    Initialize;                                     // sayım
    UpdateState(fsosRunning);   MainExecute;         // gerçek iş
    FOperationResult := fsorFinished;
  except
    on EFileSourceOperationAborting do              // Pause/Stop istisnayı yukarı atar
      FOperationResult := fsorAborted;
  end;
  Finalize;
end;
```
**Kritik desen:** `CheckOperationState` (satır 766) motorun *her blok yazımından sonra*
çağrılır; Pause durumunda thread `fsosPaused`'a geçer ve bekler. Durdurma = istisna fırlatma.
Aynı desen silme ve wipe motorunda da var.

---

## 1. KOPYALAMA (F5)

### 1.1 TC davranış spesifikasyonu [K + S + H]
```text
PROCEDURE TC_Copy(files, hedef):
  sayım = başlat (tamamlanmadan işlem başlayabilir; UI'da "?" göster [H 2135])
  her kaynak dosya/klasör için:
     hedef adı üret (RenameMask, "(2)" auto-rename [H 1353])
     EĞER hedef varsa: Çakışma Kararı (bkz. §3)  → Skip|Overwrite|YenidenAdlandır|Resume|Append
     blok modu seç:
        kaynak≠hedef disk tipinde değilse → CopyBlockSize
        değilse                           → CopyBlockSizeOther      [S]
        dosya > EŞİK (~256MB)             → CopyHugeBlockSize(Other)[S]
     EĞER API modu ise: CopyFileExW(hedef, progress-callback, NO_BUFFERING?)   [S]
     değilse: Aç(kaynak,handle açık kalır [S: CopyStayOnFile])
              DO bloku {oku→yaz; kısmi yazma→tamamlayana dek tekrar}
     VerifyCopy açıksa: hedefi diskten geri oku, içerik/boyut karşılaştır [S: VerifyCopy/VerifyBox, H 1226]
     zaman/öznitelik/akış/security/link kopyala (CopyAttributes bitleri, CopyStreams,
        CopySparseFiles, CopySecurity, CopyLinks, CopyComments)                 [S]
  Ağ hedefi (FTP/WCX): aynı akış, motor eklenti API'sine bağlanır ("Copy to server:") [S]
  arka plan: &Queue → Background Transfer Manager; cm_copy parametreleriyle scriptlenebilir [H 1617]
```

### 1.2 Fork — giriş ve sayım (`ufilesystemcopyoperation.pas:147-207`)
```pascal
procedure TFileSystemCopyOperation.Initialize;        // iplikte çalışır
begin
  TreeBuilder := TFileSystemTreeBuilder.Create(@AskQuestion, @CheckOperationState);
  TreeBuilder.SymLinkOption  := Self.SymLinkOption;   // symlink politikası
  TreeBuilder.SearchTemplate := Self.SearchTemplate;  // arama-şablonu (filtre)
  TreeBuilder.BuildFromFiles(SourceFiles);            // RECURSIVE ağaç + boyut sayımı
  FStatistics.TotalFiles := TreeBuilder.FilesCount;
  FStatistics.TotalBytes := TreeBuilder.FilesSize;
  if FVerify then FStatistics.TotalBytes := FStatistics.TotalBytes * 2;  // verify 2x iş sayılır
  FOperationHelper := TFileSystemOperationHelper.Create(
      @AskQuestion, @RaiseAbortOperation, @AppProcessMessages,
      @CheckOperationState, @UpdateStatistics, @ShowCompareFilesUI, Thread, ...);
end;

procedure TFileSystemCopyOperation.MainExecute;
begin
  FOperationHelper.ProcessTree(FSourceFilesTree);     // §1.3 motoru
end;
```

### 1.3 Fork — kopya motoru `TFileSystemOperationHelper.CopyFile` (`ufilesystemutil.pas:550`)

**(a) Boş yer kontrolü** (satır 713-743): dosya boyutu > free space →
`[Evet|Tümü|Hayır|Atla|TümünüAtla]`; `FSkipAllBigFiles` yapışkan bayrağı.

**(b) Windows API hızlı yolu** (satır 745-785) — TC'nin "standard copy method" karşılığı:
```pascal
if Assigned(FileCopyEx) and (Mode = fsohcmDefault) then
begin
  if FVerify then Options := FILE_COPY_NO_BUFFERING;      // verify'de cache atlanır
  repeat
    Result := FileCopyUAC(SourceFile.FullPath, TargetFileName,
                          Options, @FileCopyProgress, Self);   // OS ilerleme callback'i
    if not Result then
      case AskQuestion(..., [fsourRetry, fsourSkip, fsourSkipAll, fsourAbort], ...) of ...
  until not bRetryWrite;
  if Result and FVerify then
    Result := CompareFiles(SourceFile.FullPath, TargetFileName, SourceFile.Size);
  if Result then CopyProperties(SourceFile, TargetFileName);  // zaman/öznitelik SONRA
  Exit;
end;
```

**(c) Blok-döngüsü motoru** (TC'nin kendi motorunun karşılığı; satır 911-1020):
```pascal
BytesToRead := FBufferSize;                 // global IO buffer (gIoBufferSize)
if FVerify then HashInit(Context, HASH_TYPE);
while TotalBytesToRead > 0 do
begin
  if TotalBytesToRead < BytesToRead then BytesToRead := TotalBytesToRead;
  repeat
    try
      bRetryRead := False;
      BytesRead := SourceFileStream.Read(FBuffer^, BytesToRead);
      if BytesRead = 0 then Raise EReadError.Create(...);      // 0 = hata, EOF değil
      if FVerify then HashUpdate(Context, FBuffer^, BytesRead);// hash AKIŞTA hesaplanır
      repeat                                   // kısmi yazma tamamlama döngüsü
        bRetryWrite := False;
        BytesWrittenTry := TargetFileStream.Write((FBuffer+BytesWritten)^, BytesToWrite);
        if BytesWrittenTry < BytesToWrite then // yazma kısmi kaldıysa
        begin bRetryWrite := True; Dec(BytesToWrite, BytesWrittenTry); end;
      until not bRetryWrite;
    except
      on E: EWriteError do                     // disk doldu mu diye tekrar bak
        if GetDiskFreeSpace(...) and (BytesToWrite > iFreeDiskSize) then
          case AskQuestion(rsMsgNoFreeSpaceCont, [fsourYes, fsourNo, fsourSkip]) ...
    end;
  until not bRetryRead;
  doUpdate;                 // DoneBytes → istatistik + ilerleme
  AppProcessMessages;       // UI donmaz
  CheckOperationState;      // PAUSE/STOP kontrol noktası (TC'nin iptal kutusu gibi)
end;
```

**(d) Hata temizliği + hash doğrulaması** (satır 1039-1066):
```pascal
finally
  if TotalBytesToRead > 0 then            // dosyanın tamamı kopyalanamadı
    if bDeleteFile or (AskQuestion(rsMsgDeletePartiallyCopied,[fsourYes,fsourNo])=fsourYes) then
      DeleteFileUAC(TargetFileName);       // YARIM DOSYA TEMİZLİĞİ (TC de aynısını yapar)
  if Result and FVerify then
    Result := CheckFileHash(TargetFileName, Hash, SourceFile.Size);
end;
if Result then CopyProperties(SourceFile, TargetFileName);
```
`CheckFileHash` (2144): `fmOpenSync or fmOpenDirect` + **blok-boyutuna hizalanmış tampon**
(`PtrUInt(Buffer+$20000-1) and not($20000-1)`) — yani verify gerçek "diskten geri okuma"dır,
cache'ten değil (TC'nin `NO_BUFFERING` tercihinin aynısı). `CompareFiles` (2253): 8 MB çift
tampon, hizalı, `CompareDWord` ile hızlı bellek kıyası.

**(e) Resume/Append modları** (satır 644-656) — FTP/kesinti kurtarmada TC davranışı:
```pascal
fsohcmResume:
  begin
    TargetFileStream := TFileStreamUAC.Create(TargetFileName, fmOpenReadWrite or Flags);
    NewPos := TargetFileStream.Seek(0, soFromEnd);   // hedefin mevcut sonu
    SourceFileStream.Seek(NewPos, soFromBeginning);  // kaynağı oradan okumaya başla
    TotalBytesToRead := SourceFileStream.Size - NewPos;
  end;
```

### 1.4 Fork — hata diyaloğu matrisi (motor geneli)
| Hata | Seçenekler | Yapışkan bayrak |
|---|---|---|
| Kaynak açma (EFOpenError) | Retry / Skip / SkipAll / Abort | `FSkipOpenForReadingError` |
| Hedef oluşturma (EFCreateError) | Retry / Skip / SkipAll / Abort | `FSkipOpenForWritingError` |
| Okuma (EReadError) | Retry / Skip / SkipAll / Abort | `FSkipReadError` |
| Yazma (EWriteError) | Retry / Skip / SkipAll / Abort (+disk-full önce sorulur) | `FSkipWriteError` |
| Disk dolu | Evet(dene) / Hayır(durdur) / Atla | `FCheckFreeSpace := False` |
| Kısmi kopya var | Evet sil / Hayır bırak | — |
| Verify hash farklı | Skip / Abort (varsayılan Abort) | — |

### 1.5 WFX (FTP) kopya hattı
`uwfxplugincopyin/copyoutoperation.pas`: aynı ağaç deseni; farklar:
- `WfxModule.WfxStatusInfo(path, FS_STATUS_START, FInfoOperation)` → **eklentiye mod değiştir**
  (get/put) sinyali; `FS_STATUS_END`'de geri alınır (`:130, :180`).
- Motor `TWfxOperationHelper.ProcessTree` (`uwfxpluginutil.pas:105`) → `fs.GetFile/FsPutFile`
  callback'leri `FStatistics.DoneBytes`'e akar; `fsosWaitingForConnection` ile bağlantı havuzu
  senkronu (§0.3).

---

## 2. TAŞIMA (F6)

### 2.1 TC davranış spesifikasyonu [S + K]
```text
PROCEDURE TC_Move:
  hedef adı üret + çakışma kararı (F5 ile aynı diyalog motoru)
  aynı birim ve basit yeniden adlandırma ise:
      MoveFileExW(kaynak, hedef, REPLACE_EXISTING)   [S: MoveFileExW]  → biter (anlık)
  değilse (birimler arası / klasör / maske):
      = TC_Copy (tam motor) + başarılıysa sil (§4 kuralları)
      CopyDelChange: silmede çöp kutusu mu, doğrudan mı kuralı [S]
      DeleteDelay: silme-adımı gecikmesi (ağ kilidi telafisi) [S]
```

### 2.2 Fork — karar ve gövde (gerçek kod)
Klasör için **sığ mı özyinelemeli mi** kararı (`ufilesystemmoveoperation.pas:185-201`):
```pascal
function TFileSystemMoveOperation.Recursive: Boolean;
begin
  if not mbFileSameVolume(ExcludeTrailingBackslash(SourceFiles.Path),
                          ExcludeTrailingBackslash(TargetPath)) then
    Exit(True);                      // farklı birim → copy+delete → özyinelemeli
  if ((RenameMask <> '*.*') and (RenameMask <> '')) or
     (FCorrectSymlinks) or Assigned(FSearchTemplate) then
    Exit(True);                      // maske/şablon varsa içerik değişir → özyinelemeli
  Result := False;                   // aynı birim düz klasör → RENAME (anlık)
end;
```
Dosya taşıma gövdesi (`ufilesystemutil.pas:1141-1175`):
```pascal
function TFileSystemOperationHelper.MoveFile(...): Boolean;
begin
  if not (Mode in [fsohcmAppend, fsohcmResume]) then
    repeat
      RetryRename := True;
      if RenameFileUAC(SourceFile.FullPath, TargetFileName) then Exit(True); // ATOMIC rename
      if (GetLastOSError <> ERROR_NOT_SAME_DEVICE) then   // CİHAZ FARKI → sessizce fallback
        case AskQuestion(..., [fsourSkip, fsourRetry, fsourAbort, fsourSkipAll]) ...
    until RetryRename;
  // buraya düşüldüyse: birimler arası veya append/resume
  if CopyFile(SourceFile, TargetFileName, Mode) then
    Result := DeleteFile(SourceFile)          // silme hatası da Retry/Skip diyaloğuna gider
  else Result := False;
end;
```
Silme-yedeği (`:2122`): salt-okunur özniteliği otomatik düşür → `DeleteFileUAC` →
hata: `[Atla|Tekrar|Durdur|TümünüAtla]` (TC'nin `DeleteDelay` yerine Retry mekanizması).

---

## 3. ÇAKIŞMA (OVERWRITE) KARAR MOTORU

### 3.1 TC [S + H + K]
- Modlar: tek tek sor / 4-düğme / 3-düğme / sessiz-hepsi `[K]`; `Overwrite options` menüsü `[S]`.
- Gizli+System çifti ve salt-okunur için AYRI onay bayrakları:
  `OverwriteHidSys`, `OverwriteHidSysNotReadonly`, `OverwriteReadonly` `[S]`.
- `[H 1390]` **"Rename older target files, skip newer"** — hedefteki kopya yeni kaynak eskiden
  eskiyse *yeniden adlandır+koru*, yeniyse *atla*.
- `[H 1353]` hedefi birden fazla olan kopyada **auto-rename** (seçenek 5).

### 3.2 Fork — `TFileSystemOperationHelper.FileExists` (`ufilesystemutil.pas:1866`)
**v1 raporumdaki "DC'de skip-newer/rename-older yok" tespitim YANLIŞMIŞ — kodda var.**
Tam yanıt kümesi (14 seçenek, append izinli modda):
```pascal
Responses: array[0..13] of TFileSourceOperationUIResponse =
  (fsourOverwrite, fsourSkip, fsourRenameSource,          // elle yeni ad girişi
   fsourOverwriteAll, fsourSkipAll, fsourResume,          // §1.2(e) resume akışı
   fsourOverwriteOlder, fsourCancel, fsouaCompare,        // TC'deki "karşılaştır" butonu
   fsourAppend, fsourOverwriteSmaller, fsourOverwriteLarger,
   fsourAutoRenameSource, fsourAutoRenameTarget);         // "(2)" üret / hedefi "(2)"e kaçır
```
Karar fonksiyonları:
```pascal
function OverwriteOlder: TFileSourceOperationOptionFileExists;   // TC [H 1390]'ın karşılığı
begin
  if CompareDateTime(aFile.ModificationTime,
       FileTimeToDateTimeEx(mbFileGetTime(AbsoluteTargetFileName))) = GreaterThanValue then
    Result := fsoofeOverwrite     // kaynak daha YENİ → üzerine yaz
  else
    Result := fsoofeSkip;         // hedef daha yeni → koru (skip newer)
end;
function OverwriteSmaller: ...;   // kaynak.size > hedef.size → yaz
function OverwriteLarger: ...;    // kaynak.size < hedef.size → yaz
function RenameTarget: ...;       // hedefi GetNextCopyName'e taşı, sonra yaz (retry loop)
```
**Yapışkan-onay deseni:** "Tümü" seçimleri `FFileExistsOption`'a yazılır ve sonraki tüm
dosyalarda diyalog atlanır — TC'nin 4-düğme davranışı ile birebir aynı felsefe.

---

## 4. SİLME (F8 / Shift+F8)

### 4.1 TC — birebir kanıtlı davranış `[S]`
```
"&F8/Del deletes to recycle bin (Shift=directly)"
```
F8 → geri dönüşüm kutusu (Windows API; kullanıcı ayarı yok `[I]`), Shift+F8 → fiziksel
`DeleteFileW`. Onay diyaloğu 3-düğmeli; gizli/system+readonly ayrı onaylı `[K]`.

### 4.2 Fork — `TFileSystemDeleteOperation.ProcessFile` (`ufilesystemdeleteoperation.pas:166`)
```pascal
if FileIsReadOnly(aFile.Attributes) then           // salt-okunur ilk kapısı
  case AskQuestion(rsMsgFileReadOnly, [fsourYes, fsourSkip, fsourAbort, fsourAll, fsourSkipAll])...
repeat
  bRetry := False;
  if not FRecycle then
  begin
    if FileIsReadOnly(...) then FileSetReadOnlyUAC(FileName, False);  // attribute düşür
    if aFile.IsDirectory then DeleteResult := RemoveDirectoryUAC(FileName)
    else                      DeleteResult := DeleteFileUAC(FileName);
  end
  else
  begin
    DeleteResult := FileTrashUtf8(FileName);        // TEK çağrı: dosya VEYA klasör çöpe
    if not DeleteResult then
      DeleteResult := not mbFileSystemEntryExists(FileName);  // yarış: zaten gitmiş mi?
    if not DeleteResult then                        // çöp dolu/hata → doğrudan sil teklifi
      case AskQuestion(rsMsgDelToTrashForce, [fsourYes, fsourAll, fsourSkip, fsourSkipAll, fsourAbort])
  end;
  if not DeleteResult then bRetry := AskError([fsourRetry, fsourSkip, fsourSkipAll, fsourAbort]);
until bRetry = False;
```
**Zarif detay — `DeleteSubDirectory` (satır 134-164):** çöpe atma bir klasörde patlarsa
(klasör çöp kuralları kısıtlıdır), alt dosyalar teker teker **doğrudan silinir**
(`FRecycle:=False; ProcessList(SubFiles); FRecycle:=True;`) — TC'deki "kısmi klasör"
hatasının endüstriyel çözümü.

Sayım farkı: çöp modunda klasörler içe inilmeden tek birim sayılır (`:104-108`),
doğrudan silmede tam özyinelemeli `FillAndCount` (ilerleme yüzdesi gerçek olur).

---

## 5. WIPE SİLME

### 5.1 TC gerçeği — net bulgu
- `HISTORY.TXT` taraması: `wipe` → **0 sonuç** `[H]`.
- EXE'de wipe-ailesi 3 string ve hepsi **Synchronize** diyaloğuna ait `[S]`:
  `WipeDir`, `WipeTarget`, `WipeEncrypted` → anlamları: **senkron öncesi hedef dizini boşalt**
  (seçenek: şifreli arşivler dahil).
- Sonuç: **TC'de dosya-bazlı güvenli silme YOKTUR.** Shift+F8 "wipe" değildir — veriyi
  MFT kaydını siler, bloklar diskte kalır.

### 5.2 Fork — DC'de GERÇEK secure-delete motoru VAR (`ufilesystemwipeoperation.pas`)
Dosya başlığındaki spesifikasyon (satır 1-35): **DoD 5220.22-M** — "karakterle yaz,
tamamlayanı (complement) yaz, rastgele yaz"; WP 3.2 (Uri Fridman) türevi, ISAAC PRNG.

Parametreler: `FWipePassNumber := gWipePassNumber` (`uglobs.pas:3053` ini anahtarı
`WipePassNumber`, varsayılan 1 — `uglobs.pas:2065`); `FBuffer: array[0..2, 0..4095]` (3 desen).

`WipeFile` gövdesi (satır 256-382, özetlenmiş gerçek akış):
```pascal
// 1) ADI DEĞİŞTİR — içerik kazası/iptalinde kullanıcı dosyayı "göremez"
if not Rename(FileName, sTempFileName) then Exit(False);
TargetFileStream := TFileStreamUAC.Create(sTempFileName, fmOpenReadWrite or fmShareExclusive);
// 2) Her pass = 3 aşamalı yazım (j=0: desen1, j=1: complement, j=2: ISAAC-rastgele)
for i := 1 to FWipePassNumber do
  for j := 0 to 2 do
  begin
    TargetFileStream.Position := 0;
    while TotalBytesToWrite > 0 do
    begin
      if j = 2 then Fill(j);                       // her blokta YENİ rastgele üret
      BytesWrittenTry := TargetFileStream.Write(FBuffer[j, BytesWritten], BytesToWrite);
      ... kısmi yazma retry + istatistik + CheckOperationState ...
    end;
    FileFlush(TargetFileStream.Handle);            // PASAJ SONU DİSKE ZORLA (cache'i aş)
  end;
// 3) Boyutu 0'a kırp — MFT'ta boyut izi de silinsin
FileTruncate(TargetFileStream.Handle, 0);
// 4) Sil
DeleteFileUAC(sTempFileName);
```
Klasör: `WipeDir` = önce `Rename` (karışık rastgele ad) → `RemoveDirectoryUAC`.
Salt-okunur: §4 ile aynı soru-deseni (`fsoogYes/No`, `fsourSkipAll`).

### 5.3 Fork GAP
Motor + ilerleme-arayüzü (`fFileOpDlg.pas:902/948/1037` `fsoWipe` dalları) hazır;
ancak **başlatıcı komut bağlı değil** (src kökünde `CM_DEL_WIPE`/`CM_WIPE` tanımsız).
Yapılacak (kod ipucu):
```pascal
// umaincommands.pas: CM_DEL_WIPE sabiti + handler → FileSourceManager.consultOperation
//   ile fsoWipe op üret (desen: mevcut CM_DEL, param 'wipe'),
//   wincmd/DEFAULT.BAR'a "cm_Wipe" düğmesi; Shift+F8 yerine configurable hotkey.
```

---

## 6. SIKIŞTIRMA / ARŞİV (Alt+F5 / Alt+F11)

### 6.1 TC mimarisi [S + B]
```
Tüm paket işlemleri WCX protokolünden:          [S: PackFiles, PackSetDefaultParams,
   [PackerPlugins] / [PackerPlugins64]              Packedsize, packstuf]
Gömülü motor DLL'leri:                           [B: TC7Z64, TCBIT7Z64, TCLZMA64,
   ZSTD, DEFLATE, SHA (verify için)]                 TCZSTD64, TCUNZL64, LIBDEFLATE64, TCSHA64]
Paket içi sanal FS şeması:                       [S: packed_orgsize/packedsize/method/attr/date...]
SFX stub'ları: SFXHEAD.SFX + TC7Z.SFX            [B]
Bölme: SplitBytesPerFile / SplitBytesPerFileZip  [S]
Header-encrypted arşiv desteği (7z)              [H 14, 21, 338]
Arşiv senkronu: 7z/rar solid içerik kıyası       [H 238]
```
Arka plan: `AlwaysPackInBackground/AlwaysUnpackInBackground` — pack da kuyruğa girer `[S]`.

### 6.2 Fork — WCX sıkıştırma hattı (`uwcxarchivecopyinoperation.pas`)
"CopyIn = pack" eşlemesi (§0.2, `ufilesourcecopyoperation.pas:110-113` dokümantasyonu).
Akış (`MainExecute` satır 248+, `DeleteFiles` satır 435-446):
```text
1. TArchiveFileSource.Open → PackerPlugins'tan wcx DLL'i LoadPacker
2. PkSetDefaultParams (varsayılan seviye/parola) 
3. Kaynak dosyalar PkAddFiles/PkProcessFile ile eklentiye beslenir
4. "[x] kaynakları sil" seçilirse: DeleteFiles(removeFiles) → mbDeleteFile  (:326/446)
5. Tar/tar.gz gibi tek-gövde formatlarda geçici dosya yönetimi (mbDeleteFile(FTarFileName) :331)
```
Açma (unpack) = `TFileSystemCopyIn`'in tersi: `uwcxarchivecopyoutoperation.pas` (817 satır)
aynı §1 ağaç motorunu `fs.ExtractFile` callback'iyle besler.
**Yok:** SFX stub ekleme, arşiv bölme (dosya-split ayrı: `ufilesystemsplitoperation.pas`),
header-encryption.

---

## 7. SENKRONİZASYON (Synchronize Dirs)

### 7.1 TC [I + S + H]
- Kalıcı durum: `SyncFlags=9`, `SyncButtons=60` (bitmask), `SyncTabs/SyncX/Y/DX/DY` —
  **çoklu profil/sekme** `[I]`.
- Karşılaştırma: boyut+tarih | içerik; **arşiv-İÇİ** kıyas (7z/rar solid) `[H 238]`;
  şifreli adlı 7z'ler ayrı parola akışıyla `[H 14/338]`.
- FTP: checksum tutuyorsa resume, `[H 524]`; gerekiyorsa önce temp'e indir
  (`SyncDownloadToTempIfNeeded` `[S]`).
- Filtre sözdizimi: `*.*|"! PRIVE\POPPeeper\"` (include | `!`-exclude) `[H 329]`.
- Eylemler: yeni/farklı kopyala (L→R, R→L, çift), delete surplus/orphaned, **Wipe target**
  (`WipeDir/WipeTarget/WipeEncrypted` `[S]`); `SyncConfirmOverwrite`, `SyncChangeDirMode` `[S]`.
- Hotlist + geçmiş + log `[S: SyncHotlistButton, SYNCHISTORY]`.

### 7.2 Fork — model (`usyncdirsmodel.pas:19`)
```pascal
TSyncRecState = (srsUnknown, srsEqual, srsNotEq, srsCopyToLeft, srsCopyToRight,
                 srsDeleteLeft, srsDeleteRight, srsDeleteBoth, srsDoNothing,
                 srsNextAction, srsNoAction, srsDeleted);
// UI sembolleri (usyncdirsservice.pas:20):  '?' '=' '!=' '<-' '->' 'X_' '_X' 'XX'
TSyncDirsCompareFlag = (cfOnlySelected, cfEmptyDirs, cfAsymmetric, cfSubdirs,
                        cfByContent, cfIgnoreDate, cfNtfsShift);
```
Karar matematiği: önce **state** (tespit), sonra **action** (onaylanmış eylem);
action boşsa state kopyalanır (`rec.action := rec.state` — service:1437).
`cfAsymmetric` tek-yönlü mod: içerik farklıysa '!=' yerine direkt '->' (sağa kopyala).

### 7.3 Fork — içerik kıyas motoru (`usyncdirsservice.pas:1339-1453`)
`TSyncDirsCheckContentThread` (ayrı TThread): iki katlı ağaç (`TTwoLevelTree`) üzerinden
yalnız `state=srsUnknown` çiftleri için:
```pascal
File1 := TFileStreamUAC.Create(sol, fmOpenRead or fmShareDenyWrite or fmOpenSync or fmOpenDirect);
File2 := ...;                                  // hizalı 8MB tampon, BLOCK_SIZE=$20000
repeat
  Count := Min(BUF_LEN, Size - DoneBytes);
  File1.ReadBuffer(...); File2.ReadBuffer(...);
  Result := CompareDWord(B1^, B2^, Count div SizeOf(DWord)) = 0;   // hızlı yolu
  UpdateStatistics(Statistics);                 // UI ilerlemesi Synchronize ile
  until Terminated or not Result or (DoneBytes >= Size);
if isEqual then rec.state := srsEqual
else if cfAsymmetric in rec.option.flags then rec.state := srsCopyToRight
else rec.state := srsNotEq;
```

### 7.4 Fork — eylem yürütme: **Sync ayrı motor YAZMAZ**
`TSyncDirsUtil.copyFiles/deleteFiles` (service:72-81) → `FileSourceManager.consultOperation`
ile gerçek **fsoCopy/fsoDelete** operasyonu üretir ve §1/§4 motorlarının tamamını
(çakışma diyaloğu, verify, kuyruk, ilerleme) yeniden kullanır (`:241-275`).
Yani DC senkronu = "karşılaştır → TFiles grupları → aynı F5/F8 operasyonları".

### 7.5 Fork GAP'ları (kanıtlı)
```pascal
// usyncdirsservice.pas:277-290  — GERÇEK KOD:
class function TSyncDirsUtil.supportsCompareByContent(...): Boolean;
begin Result := self.isBothFileSystemFileSource(fileSources); end;   // ← WFX'te FALSE
class function TSyncDirsUtil.supportsVerify(...): Boolean;
begin Result := self.isBothFileSystemFileSource(fileSources); end;   // ← WFX'te FALSE
```
| Gap | Etki | Çözüm yönü |
|---|---|---|
| İçerik kıyas/verify WFX'te kapalı | FTP senkronu boyut+tarih'e mahkûm (TC resume-checksum yapabiliyor `[H 524]`) | WFX `GetFile`'ı memory-stream'e okuyup hash; ya da `SyncDownloadToTempIfNeeded` deseni |
| **Wipe target** yok | TC'nin "hedefi boşalt" garantisi yok | Yürütme öncesi: hedef `TFiles` → §4 DeleteOperation (`FRecycle:=False`) |
| Arşiv-senkron yok | TC 7z/rar içeriğini kıyaslıyor `[H 238]` | WcxArchive file-source zaten var; `CompareByContent`'ı source-agnostic yapıp `ExtractFile→hash` eklemek |
| Sync→WFX kopya akışı test edilmedi | v0.0.2'de WFX yeni | Dene: senkron penceresinde FTP kökü seç → consultOperation fscrSuccess döner mi |

---

## 8. GÜNCEL YOL HARİTASI (v1 raporunun gap tablosu düzeltildi)

1. ~~"skip newer/rename older" eklemek~~ — **zaten var** (`fsoofeOverwriteOlder`, §3.2). ✓
2. ~~VerifyCopy yazmak~~ — **zaten var ve cache-aware** (§1.3d). ✓
3. **Wipe tetikleyicisini bağla** (§5.3) — motor hazır, komut eksik; en küçük iş.
4. **Sync'e Wipe-target adımı** (§7.5) — TC parity'si; DeleteOperation yeniden kullanımıyla ~100 satır.
5. **Sync WFX içerik kıyas** — TC'den fazlası olur; `supportsCompareByContent` şartını
   WFX'e genişlet.
6. SFX/split (WCX tarafı) — en maliyetli, en sona.

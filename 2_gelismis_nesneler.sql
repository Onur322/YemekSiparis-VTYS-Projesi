
-- ============================================================
-- 2. VERİTABANI PROGRAMLANABİLİRLİĞİ (GÖRÜNÜMLER, TRIGGERS & INDEXES)
-- ============================================================

GO
CREATE OR ALTER VIEW vw_AktifRestoranMenuleri AS
SELECT
    r.RestoranID,
    r.RestoranAdi,
    r.Puan             AS RestoranPuani,
    k.KategoriAdi,
    u.UrunID,
    u.UrunAdi,
    u.Aciklama,
    u.Fiyat
FROM Restoranlar r
JOIN MenuUrunleri u  ON r.RestoranID  = u.RestoranID  AND u.IsActive = 1
LEFT JOIN Kategoriler k ON u.KategoriID = k.KategoriID AND k.IsActive = 1
WHERE r.IsActive = 1;
GO

CREATE OR ALTER VIEW vw_AskidaYemekHavuzDurumu AS
SELECT
    r.RestoranID,
    r.RestoranAdi,
    h.MevcutBakiye,
    h.ToplamBagis,
    h.ToplamKullanim,
    (SELECT COUNT(*) FROM AskidaYemekBagislari b WHERE b.RestoranID = r.RestoranID) AS ToplamBagisSayisi,
    (SELECT COUNT(*) FROM AskidaYemekKullanim  kul WHERE kul.RestoranID = r.RestoranID) AS ToplamKullanimSayisi,
    h.SonGuncelleme
FROM AskidaYemekHavuzu h
JOIN Restoranlar r ON h.RestoranID = r.RestoranID;
GO

CREATE OR ALTER VIEW vw_MusteriSiparisDurumu AS
SELECT
    k.KullaniciID,
    k.Ad + ' ' + k.Soyad AS MusteriAdi,
    k.Email,
    COUNT(s.SiparisID)           AS ToplamSiparis,
    SUM(s.ToplamTutar)           AS ToplamHarcama,
    AVG(s.ToplamTutar)           AS OrtalamaSebet,
    MAX(s.OlusturmaTarihi)       AS SonSiparisTarihi
FROM Kullanicilar k
LEFT JOIN Siparisler s ON k.KullaniciID = s.KullaniciID AND s.Durum = 'TeslimEdildi'
WHERE k.Rol = 'Musteri' AND k.IsActive = 1
GROUP BY k.KullaniciID, k.Ad, k.Soyad, k.Email;
GO

GO
CREATE OR ALTER TRIGGER trg_SiparisTeslimEdildi
ON Siparisler
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1 FROM inserted i
        JOIN deleted d ON i.SiparisID = d.SiparisID
        WHERE i.Durum = 'TeslimEdildi' AND d.Durum <> 'TeslimEdildi'
    )
    BEGIN
        UPDATE r
        SET r.ToplamCiro = r.ToplamCiro + i.ToplamTutar
        FROM Restoranlar r
        JOIN inserted i ON r.RestoranID = i.RestoranID
        JOIN deleted  d ON i.SiparisID  = d.SiparisID
        WHERE i.Durum = 'TeslimEdildi' AND d.Durum <> 'TeslimEdildi' AND i.AskidaYemekMi = 0;

        UPDATE r
        SET r.Puan = ISNULL((
            SELECT AVG(CAST(dg.Puan AS DECIMAL(3,2)))
            FROM Degerlendirmeler dg
            WHERE dg.RestoranID = r.RestoranID
        ), 0.00)
        FROM Restoranlar r
        JOIN inserted i ON r.RestoranID = i.RestoranID
        WHERE i.Durum = 'TeslimEdildi';
    END
END;
GO

CREATE OR ALTER TRIGGER trg_AskidaBagisHavuzGuncelle
ON AskidaYemekBagislari
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE h
    SET h.MevcutBakiye  = h.MevcutBakiye  + i.BakiyeMiktar,
        h.ToplamBagis   = h.ToplamBagis   + i.BakiyeMiktar,
        h.SonGuncelleme = GETDATE()
    FROM AskidaYemekHavuzu h
    JOIN inserted i ON h.RestoranID = i.RestoranID;
END;
GO

CREATE OR ALTER TRIGGER trg_AskidaKullanimBakiyeDus
ON AskidaYemekKullanim
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN AskidaYemekHavuzu h ON i.RestoranID = h.RestoranID
        WHERE h.MevcutBakiye < i.KullanilanBakiye
    )
    BEGIN
        RAISERROR('HATA: İstediğiniz restoranın Askıda Yemek havuzunda yeterli bakiye bulunmamaktadır!', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    UPDATE h
    SET h.MevcutBakiye   = h.MevcutBakiye   - i.KullanilanBakiye,
        h.ToplamKullanim = h.ToplamKullanim  + i.KullanilanBakiye,
        h.SonGuncelleme  = GETDATE()
    FROM AskidaYemekHavuzu h
    JOIN inserted i ON h.RestoranID = i.RestoranID;
END;
GO

CREATE INDEX IX_Siparisler_Durum_Tarih ON Siparisler (Durum, OlusturmaTarihi DESC);
CREATE INDEX IX_MenuUrunleri_Restoran_Aktif ON MenuUrunleri (RestoranID, IsActive);
CREATE INDEX IX_Kullanicilar_Email ON Kullanicilar (Email);
GO
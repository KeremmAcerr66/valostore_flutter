import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'models.dart';

typedef JsonMap = Map<String, dynamic>;

class _NameIcon {
  final String name;
  final String iconUrl;

  const _NameIcon(this.name, this.iconUrl);
}

class _AccessoryMeta {
  final String name;
  final String iconUrl;
  final String label;

  const _AccessoryMeta(this.name, this.iconUrl, this.label);
}

class _SectionResult {
  final List<SkinItem> items;
  final int remainingSeconds;

  const _SectionResult(this.items, this.remainingSeconds);
}

class _LoadoutInfo {
  final Map<String, String> equippedChromas;
  final String equippedCardId;
  final String equippedTitleId;
  final Set<String> equippedSprayIds;
  final Set<String> equippedBuddyIds;

  const _LoadoutInfo({
    required this.equippedChromas,
    required this.equippedCardId,
    required this.equippedTitleId,
    required this.equippedSprayIds,
    required this.equippedBuddyIds,
  });
}

class _OrderedWeapon {
  final int order;
  final WeaponItem weapon;

  const _OrderedWeapon(this.order, this.weapon);
}

class ValoApiService {
  final http.Client _client = http.Client();

  static const _vpCurrencyId = '85ad13f7-3d1b-5128-9eb2-7cd8ee0b5741';
  static const _rpCurrencyId = 'e59aa87c-4cbf-517a-5983-6e81511be9b7';
  static const _kcCurrencyId = '85ca954a-41f2-ce94-9b45-8ca3dd39a00d';
  static const _skinLevelTypeId = 'e7c63390-eda7-46e0-bb7a-a6abdacd2433';
  static const _playerCardTypeId = '3f296c07-64c3-494c-923b-fe692a4fa1bd';
  static const _playerTitleTypeId = 'de7caa6b-adf7-4588-bbd1-143831e786c6';
  static const _sprayTypeId = 'd5f120f8-ff8c-4aac-92ea-f2b5acbe9475';
  static const _buddyTypeId = 'dd3bf334-87f3-40bd-b043-682a57a8dc3a';

  static const _clientPlatform =
      'ew0KCSJwbGF0Zm9ybVR5cGUiOiAiUEMiLA0KCSJwbGF0Zm9ybU9TIjogIldpbmRvd3MiLA0KCSJwbGF0Zm9ybU9TVmVyc2lvbiI6ICIxMC4wLjE5MDQyLjEuMjU2LjY0Yml0IiwNCgkicGxhdGZvcm1DaGlwc2V0IjogIlVua25vd24iDQp9';

  List<dynamic>? _cachedSkinsArray;
  Set<String>? _cachedContractSkinIds;
  final Map<String, List<KillSoundItem>> _cachedKillSounds = {};

  String _str(JsonMap map, String key, [String fallback = '']) {
    final val = map[key];
    if (val is String && val.isNotEmpty) return val;
    return fallback;
  }

  JsonMap _map(JsonMap map, String key) {
    final val = map[key];
    if (val is JsonMap) return val;
    return <String, dynamic>{};
  }

  List<dynamic> _list(JsonMap map, String key) {
    final val = map[key];
    if (val is List<dynamic>) return val;
    return const <dynamic>[];
  }

  int _int(JsonMap map, String key, [int fallback = 0]) {
    final val = map[key];
    if (val is num) return val.toInt();
    return fallback;
  }

  Future<String?> _fetchWithDiskCache(
      String cacheKey,
      String url, {
        int maxAgeHours = 24,
      }) async {
    try {
      final dir = await getTemporaryDirectory();
      final cacheFile = File('${dir.path}/valo_json_$cacheKey.json');
      final maxAgeMs = maxAgeHours * 60 * 60 * 1000;

      if (await cacheFile.exists()) {
        final modified = await cacheFile.lastModified();
        final age = DateTime.now().millisecondsSinceEpoch -
            modified.millisecondsSinceEpoch;
        if (age < maxAgeMs) {
          final cached = await cacheFile.readAsString();
          if (cached.isNotEmpty) return cached;
        }
      }

      final resp = await _client.get(Uri.parse(url));
      if (resp.statusCode == 200 && resp.body.isNotEmpty) {
        await cacheFile.writeAsString(resp.body);
        return resp.body;
      }
    } catch (_) {}
    return null;
  }

  Future<File?> downloadFileToTemp(String url, String fileName) async {
    try {
      final resp = await _client.get(
        Uri.parse(url),
        headers: const {'User-Agent': 'Mozilla/5.0'},
      );
      if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) return null;
      final dir = await getTemporaryDirectory();
      final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final file = File('${dir.path}/$safeName');
      await file.writeAsBytes(resp.bodyBytes);
      return file;
    } catch (_) {
      return null;
    }
  }

  Future<StoreData> getFullStore(String accessToken) async {
    final entitlementsFuture = _getEntitlementsToken(accessToken);
    final puuidFuture = _getPuuid(accessToken);
    final versionFuture = _getClientVersion();

    final entitlementsToken = await entitlementsFuture;
    final puuid = await puuidFuture;
    final clientVersion = await versionFuture;

    final walletFuture = _getWallet(
      accessToken,
      entitlementsToken,
      puuid,
      clientVersion,
    );
    final storefrontFuture = _fetchStorefront(
      accessToken,
      entitlementsToken,
      puuid,
      clientVersion,
    );
    final ownedSkinsFuture = _getOwnedItemIds(
      accessToken,
      entitlementsToken,
      puuid,
      clientVersion,
      _skinLevelTypeId,
    );
    final ownedCardsFuture = _getOwnedItemIds(
      accessToken,
      entitlementsToken,
      puuid,
      clientVersion,
      _playerCardTypeId,
    );
    final ownedTitlesFuture = _getOwnedItemIds(
      accessToken,
      entitlementsToken,
      puuid,
      clientVersion,
      _playerTitleTypeId,
    );
    final ownedSpraysFuture = _getOwnedItemIds(
      accessToken,
      entitlementsToken,
      puuid,
      clientVersion,
      _sprayTypeId,
    );
    final ownedBuddiesFuture = _getOwnedItemIds(
      accessToken,
      entitlementsToken,
      puuid,
      clientVersion,
      _buddyTypeId,
    );
    final loadoutFuture = _getLoadoutInfo(
      accessToken,
      entitlementsToken,
      puuid,
      clientVersion,
    );

    final wallet = await walletFuture;
    final root = await storefrontFuture;

    final skinsPanel = _map(root, 'SkinsPanelLayout');
    final dailyRemaining = _int(
      skinsPanel,
      'SingleItemOffersRemainingDurationInSeconds',
    );
    final dailyOffers = _list(skinsPanel, 'SingleItemStoreOffers');

    final dailyFuture = _parseDailySkins(dailyOffers);
    final bundleFuture = _parseBundles(root);
    final accessoryFuture = _parseAccessories(root);
    final nightMarketFuture = _parseNightMarket(root);

    final dailySkins = await dailyFuture;
    final bundleResult = await bundleFuture;
    final accessoryResult = await accessoryFuture;
    final nightMarketResult = await nightMarketFuture;
    final loadout = await loadoutFuture;

    return StoreData(
      wallet: wallet,
      dailySkins: dailySkins,
      dailyRemainingSeconds: dailyRemaining,
      bundles: bundleResult.items,
      bundleRemainingSeconds: bundleResult.remainingSeconds,
      accessories: accessoryResult.items,
      accessoryRemainingSeconds: accessoryResult.remainingSeconds,
      nightMarket: nightMarketResult.items,
      nightMarketRemainingSeconds: nightMarketResult.remainingSeconds,
      ownedSkinLevelIds: await ownedSkinsFuture,
      ownedCardIds: await ownedCardsFuture,
      ownedTitleIds: await ownedTitlesFuture,
      ownedSprayIds: await ownedSpraysFuture,
      ownedBuddyIds: await ownedBuddiesFuture,
      equippedChromaByWeapon: loadout.equippedChromas,
      equippedCardId: loadout.equippedCardId,
      equippedTitleId: loadout.equippedTitleId,
      equippedSprayIds: loadout.equippedSprayIds,
      equippedBuddyIds: loadout.equippedBuddyIds,
    );
  }

  Future<List<SkinItem>> _parseDailySkins(List<dynamic> dailyOffers) {
    return Future.wait(
      dailyOffers.map((e) async {
        final offer = e as JsonMap;
        final offerId = _str(offer, 'OfferID');
        final cost = _map(offer, 'Cost');
        final priceVp = _int(cost, _vpCurrencyId);
        final details = await _getSkinDetails(offerId);
        return SkinItem(
          uuid: offerId,
          name: details.name,
          iconUrl: details.iconUrl,
          priceText: '$priceVp VP',
          isSkin: true,
        );
      }),
    );
  }

  Future<_SectionResult> _parseBundles(JsonMap root) async {
    final featured = root['FeaturedBundle'];
    if (featured is! JsonMap) {
      return const _SectionResult(<SkinItem>[], 0);
    }

    final remaining = _int(featured, 'BundleRemainingDurationInSeconds');
    final bundlesArray = _list(featured, 'Bundles');
    final list = <SkinItem>[];

    for (final b in bundlesArray) {
      final bundleObj = b as JsonMap;
      final bundleUuid = _str(bundleObj, 'DataAssetID');
      final totalCost = _map(bundleObj, 'TotalDiscountedCost');
      final totalPrice = _int(totalCost, _vpCurrencyId);

      final headerInfo = await _getBundleDetails(bundleUuid);
      list.add(
        SkinItem(
          uuid: bundleUuid,
          name: headerInfo.name,
          iconUrl: headerInfo.iconUrl,
          priceText: totalPrice > 0 ? '$totalPrice VP' : 'Paket',
          subText: 'Vitrin Paketi',
          isSkin: false,
        ),
      );

      final items = _list(bundleObj, 'Items');
      final bundleItems = await Future.wait(
        items.map((j) async {
          final wrapper = j as JsonMap;
          final itemObj = _map(wrapper, 'Item');
          final itemTypeId = _str(itemObj, 'ItemTypeID');
          final itemId = _str(itemObj, 'ItemID');
          final basePrice = _int(wrapper, 'BasePrice');
          final discPrice = _int(wrapper, 'DiscountedPrice', basePrice);
          final priceLabel =
          discPrice == 0 ? 'Paketle Ücretsiz' : '$discPrice VP';

          if (itemTypeId == _skinLevelTypeId) {
            final s = await _getSkinDetails(itemId);
            return SkinItem(
              uuid: itemId,
              name: s.name,
              iconUrl: s.iconUrl,
              priceText: priceLabel,
              subText: 'Paket İçeriği (Detay için tıkla)',
              isSkin: true,
            );
          }

          final a = await _getAccessoryDetails(itemTypeId, itemId);
          return SkinItem(
            uuid: itemId,
            name: a.name,
            iconUrl: a.iconUrl,
            priceText: priceLabel,
            subText: a.label,
            isSkin: false,
          );
        }),
      );
      list.addAll(bundleItems);
    }

    return _SectionResult(list, remaining);
  }

  Future<_SectionResult> _parseAccessories(JsonMap root) async {
    final accStore = root['AccessoryStore'];
    if (accStore is! JsonMap) {
      return const _SectionResult(<SkinItem>[], 0);
    }

    final remaining = _int(
      accStore,
      'AccessoryStoreRemainingDurationInSeconds',
    );
    final accOffers = _list(accStore, 'AccessoryStoreOffers');
    final items = await Future.wait(
      accOffers.map((e) async {
        final wrapper = e as JsonMap;
        final offer = _map(wrapper, 'Offer');
        final cost = _map(offer, 'Cost');
        final priceKc = _int(cost, _kcCurrencyId);
        final rewards = _list(offer, 'Rewards');
        if (rewards.isEmpty) return null;

        final reward = rewards[0] as JsonMap;
        final itemTypeId = _str(reward, 'ItemTypeID');
        final itemId = _str(reward, 'ItemID');
        final a = await _getAccessoryDetails(itemTypeId, itemId);
        return SkinItem(
          uuid: itemId,
          name: a.name,
          iconUrl: a.iconUrl,
          priceText: '$priceKc KC',
          subText: a.label,
          isSkin: false,
        );
      }),
    );

    return _SectionResult(items.whereType<SkinItem>().toList(), remaining);
  }

  Future<_SectionResult> _parseNightMarket(JsonMap root) async {
    final bonusStore = root['BonusStore'];
    if (bonusStore is! JsonMap) {
      return const _SectionResult(<SkinItem>[], 0);
    }

    final remaining = _int(bonusStore, 'BonusStoreRemainingDurationInSeconds');
    final bonusOffers = _list(bonusStore, 'BonusStoreOffers');
    final items = await Future.wait(
      bonusOffers.map((e) async {
        final item = e as JsonMap;
        final offer = _map(item, 'Offer');
        final offerId = _str(offer, 'OfferID');
        final cost = _map(offer, 'Cost');
        final discountCosts = _map(item, 'DiscountCosts');
        final originalPrice = _int(cost, _vpCurrencyId);
        final discountPrice = _int(discountCosts, _vpCurrencyId);
        final discountPercent = _int(item, 'DiscountPercent');
        final s = await _getSkinDetails(offerId);
        return SkinItem(
          uuid: offerId,
          name: s.name,
          iconUrl: s.iconUrl,
          priceText: '$discountPrice VP',
          subText: 'Eski: $originalPrice VP (-%$discountPercent)',
          isSkin: true,
        );
      }),
    );

    return _SectionResult(items, remaining);
  }

  Future<SkinFullDetails?> getSkinFullDetails(String skinLevelUuid) async {
    if (_cachedSkinsArray == null) {
      final raw = await _fetchWithDiskCache(
        'all_skins_tr',
        'https://valorant-api.com/v1/weapons/skins?language=tr-TR',
      );
      if (raw != null) {
        final decoded = jsonDecode(raw) as JsonMap;
        _cachedSkinsArray = decoded['data'] as List<dynamic>?;
      }
    }

    final skins = _cachedSkinsArray;
    if (skins == null) return null;

    for (final s in skins) {
      final skin = s as JsonMap;
      final levelsArr = _list(skin, 'levels');
      final matched = levelsArr.any(
            (l) => _str(l as JsonMap, 'uuid') == skinLevelUuid,
      );
      if (!matched) continue;

      final skinName = _str(skin, 'displayName', 'Skin');
      final chromasArr = _list(skin, 'chromas');
      final chromas = <SkinChroma>[];

      for (var c = 0; c < chromasArr.length; c++) {
        final cObj = chromasArr[c] as JsonMap;
        final cName = _str(cObj, 'displayName', 'Renk ${c + 1}');
        final cIcon = _str(cObj, 'fullRender', _str(cObj, 'displayIcon'));
        final cSwatch = _str(cObj, 'swatch');
        final cVideo = _str(cObj, 'streamedVideo');
        chromas.add(
          SkinChroma(
            name: cName,
            iconUrl: cIcon,
            swatchUrl: cSwatch,
            videoUrl: cVideo,
            rpCost: c == 0 ? 0 : 15,
          ),
        );
      }

      final levels = <SkinLevel>[];
      for (var l = 0; l < levelsArr.length; l++) {
        final lObj = levelsArr[l] as JsonMap;
        final lName = _str(lObj, 'displayName', 'Seviye ${l + 1}');
        final lIcon = _str(lObj, 'displayIcon');
        final lVideo = _str(lObj, 'streamedVideo');
        levels.add(
          SkinLevel(
            levelNumber: l + 1,
            name: lName,
            iconUrl: lIcon,
            videoUrl: lVideo,
            rpCost: l == 0 ? 0 : 10,
          ),
        );
      }

      return SkinFullDetails(name: skinName, chromas: chromas, levels: levels);
    }

    return null;
  }

  Future<Set<String>> _getOwnedItemIds(
      String accessToken,
      String entitlementsToken,
      String puuid,
      String clientVersion,
      String itemTypeId,
      ) async {
    try {
      final resp = await _client.get(
        Uri.parse('https://pd.eu.a.pvp.net/store/v1/entitlements/$puuid/$itemTypeId'),
        headers: {
          'Authorization': 'Bearer $accessToken',
          'X-Riot-Entitlements-JWT': entitlementsToken,
          'X-Riot-ClientPlatform': _clientPlatform,
          'X-Riot-ClientVersion': clientVersion,
        },
      );
      if (resp.statusCode != 200) return <String>{};
      final decoded = jsonDecode(resp.body) as JsonMap;
      final arr = _list(decoded, 'Entitlements');
      final ids = <String>{};
      for (final e in arr) {
        final itemId = _str(e as JsonMap, 'ItemID');
        if (itemId.isNotEmpty) ids.add(itemId);
      }
      return ids;
    } catch (_) {
      return <String>{};
    }
  }

  Future<_LoadoutInfo> _getLoadoutInfo(
      String accessToken,
      String entitlementsToken,
      String puuid,
      String clientVersion,
      ) async {
    try {
      final resp = await _client.get(
        Uri.parse('https://pd.eu.a.pvp.net/personalization/v2/players/$puuid/playerloadout'),
        headers: {
          'Authorization': 'Bearer $accessToken',
          'X-Riot-Entitlements-JWT': entitlementsToken,
          'X-Riot-ClientPlatform': _clientPlatform,
          'X-Riot-ClientVersion': clientVersion,
        },
      );
      if (resp.statusCode != 200) {
        return const _LoadoutInfo(
          equippedChromas: {},
          equippedCardId: '',
          equippedTitleId: '',
          equippedSprayIds: {},
          equippedBuddyIds: {},
        );
      }
      final root = jsonDecode(resp.body) as JsonMap;
      final guns = _list(root, 'Guns');
      final gunMap = <String, String>{};
      final buddyIds = <String>{};
      for (final g in guns) {
        final gun = g as JsonMap;
        final wId = _str(gun, 'ID');
        final cId = _str(gun, 'ChromaID');
        if (wId.isNotEmpty && cId.isNotEmpty) {
          gunMap[wId] = cId;
        }
        final charmId = _str(gun, 'CharmID');
        final charmLevelId = _str(gun, 'CharmLevelID');
        if (charmId.isNotEmpty) buddyIds.add(charmId);
        if (charmLevelId.isNotEmpty) buddyIds.add(charmLevelId);
      }

      final sprays = _list(root, 'Sprays');
      final sprayIds = <String>{};
      for (final s in sprays) {
        final spId = _str(s as JsonMap, 'SprayID');
        if (spId.isNotEmpty) sprayIds.add(spId);
      }

      final identity = _map(root, 'Identity');
      return _LoadoutInfo(
        equippedChromas: gunMap,
        equippedCardId: _str(identity, 'PlayerCardID'),
        equippedTitleId: _str(identity, 'PlayerTitleID'),
        equippedSprayIds: sprayIds,
        equippedBuddyIds: buddyIds,
      );
    } catch (_) {
      return const _LoadoutInfo(
        equippedChromas: {},
        equippedCardId: '',
        equippedTitleId: '',
        equippedSprayIds: {},
        equippedBuddyIds: {},
      );
    }
  }

  Future<Set<String>> _getContractSkinLevelIds() async {
    if (_cachedContractSkinIds != null) return _cachedContractSkinIds!;
    final raw = await _fetchWithDiskCache(
      'contracts',
      'https://valorant-api.com/v1/contracts',
    );
    if (raw == null) return <String>{};

    final ids = <String>{};
    try {
      final contracts = _list(jsonDecode(raw) as JsonMap, 'data');
      for (final c in contracts) {
        final content = _map(c as JsonMap, 'content');
        final chapters = _list(content, 'chapters');
        for (final ch in chapters) {
          final chapter = ch as JsonMap;
          for (final lv in _list(chapter, 'levels')) {
            final reward = _map(lv as JsonMap, 'reward');
            if (_str(reward, 'type').toLowerCase() == 'equippableskinlevel') {
              final uuid = _str(reward, 'uuid');
              if (uuid.isNotEmpty) ids.add(uuid);
            }
          }
          for (final fr in _list(chapter, 'freeRewards')) {
            final reward = fr as JsonMap;
            if (_str(reward, 'type').toLowerCase() == 'equippableskinlevel') {
              final uuid = _str(reward, 'uuid');
              if (uuid.isNotEmpty) ids.add(uuid);
            }
          }
        }
      }
    } catch (_) {
      return <String>{};
    }

    if (ids.isNotEmpty) _cachedContractSkinIds = ids;
    return ids;
  }

  Future<List<WeaponItem>> getAllWeapons(StoreData data) async {
    final contractFuture = _getContractSkinLevelIds();
    final weaponsFuture = _fetchWithDiskCache(
      'weapons_tr',
      'https://valorant-api.com/v1/weapons?language=tr-TR',
    );
    final cardsFuture = _fetchWithDiskCache(
      'playercards_tr',
      'https://valorant-api.com/v1/playercards?language=tr-TR',
    );
    final titlesFuture = _fetchWithDiskCache(
      'playertitles_tr',
      'https://valorant-api.com/v1/playertitles?language=tr-TR',
    );
    final spraysFuture = _fetchWithDiskCache(
      'sprays_tr',
      'https://valorant-api.com/v1/sprays?language=tr-TR',
    );
    final buddiesFuture = _fetchWithDiskCache(
      'buddies_tr',
      'https://valorant-api.com/v1/buddies?language=tr-TR',
    );

    final contractSkinIds = await contractFuture;
    final weaponsStr = await weaponsFuture;
    if (weaponsStr == null) throw Exception('Silahlar alınamadı');
    final dataArr = _list(jsonDecode(weaponsStr) as JsonMap, 'data');

    const categoryMap = {
      'EEquippableCategory::Sidearm': ('TABANCALAR', 1),
      'EEquippableCategory::SMG': ('HAFİF MAKİNELİLER', 2),
      'EEquippableCategory::Shotgun': ('POMPALILAR', 3),
      'EEquippableCategory::Rifle': ('TÜFEKLER', 4),
      'EEquippableCategory::Sniper': ('KESKİN NİŞANCILAR', 5),
      'EEquippableCategory::Heavy': ('AĞIR SİLAHLAR', 6),
      'EEquippableCategory::Melee': ('YAKIN DÖVÜŞ', 7),
    };

    const limitedWords = [
      'champions',
      'arcane',
      'vct',
      'lock//in',
      'ignite',
      'alev',
      'riotx',
    ];

    final ordered = <_OrderedWeapon>[];

    for (final w in dataArr) {
      final wObj = w as JsonMap;
      final wUuid = _str(wObj, 'uuid');
      final wName = _str(wObj, 'displayName');
      final wIcon = _str(wObj, 'displayIcon');
      final rawCat = _str(wObj, 'category');
      final catInfo = categoryMap[rawCat] ?? ('DİĞER', 99);

      final equippedChromaId = data.equippedChromaByWeapon[wUuid];
      var equippedIconUrl = '';

      final skinsArr = _list(wObj, 'skins');
      final skinEntries = <WeaponSkinEntry>[];

      for (final s in skinsArr) {
        final sObj = s as JsonMap;
        final sName = _str(sObj, 'displayName');
        final themeUuid = _str(sObj, 'themeUuid');
        final lowerName = sName.toLowerCase();

        if (themeUuid == '0d7a5bfb-4850-098e-1821-d989bbfd58a8' ||
            lowerName.startsWith('standart') ||
            lowerName.startsWith('rastgele')) {
          continue;
        }

        final chromasArr = _list(sObj, 'chromas');
        final chromas = <SkinChroma>[];
        for (var c = 0; c < chromasArr.length; c++) {
          final cObj = chromasArr[c] as JsonMap;
          final cUuid = _str(cObj, 'uuid');
          final cName = _str(cObj, 'displayName', 'Renk ${c + 1}');
          final cIcon = _str(cObj, 'fullRender', _str(cObj, 'displayIcon'));
          final cSwatch = _str(cObj, 'swatch');
          final cVideo = _str(cObj, 'streamedVideo');
          if (cUuid == equippedChromaId && cIcon.isNotEmpty) {
            equippedIconUrl = cIcon;
          }
          chromas.add(
            SkinChroma(
              name: cName,
              iconUrl: cIcon,
              swatchUrl: cSwatch,
              videoUrl: cVideo,
              rpCost: c == 0 ? 0 : 15,
            ),
          );
        }

        var isOwned = false;
        var isFromContract = false;
        final levelsArr = _list(sObj, 'levels');
        final levels = <SkinLevel>[];
        for (var l = 0; l < levelsArr.length; l++) {
          final lObj = levelsArr[l] as JsonMap;
          final lUuid = _str(lObj, 'uuid');
          if (data.ownedSkinLevelIds.contains(lUuid)) isOwned = true;
          if (contractSkinIds.contains(lUuid)) isFromContract = true;
          final lName = _str(lObj, 'displayName', 'Seviye ${l + 1}');
          final lIcon = _str(lObj, 'displayIcon');
          final lVideo = _str(lObj, 'streamedVideo');
          levels.add(
            SkinLevel(
              levelNumber: l + 1,
              name: lName,
              iconUrl: lIcon,
              videoUrl: lVideo,
              rpCost: l == 0 ? 0 : 10,
            ),
          );
        }

        var bestIcon = _str(sObj, 'displayIcon');
        if (bestIcon.isEmpty && chromas.isNotEmpty) {
          bestIcon = chromas.first.iconUrl;
        }
        if (bestIcon.isEmpty && levels.isNotEmpty) {
          bestIcon = levels.first.iconUrl;
        }

        final parts = <String>[];
        if (chromas.length > 1) parts.add('${chromas.length} Renk');
        if (levels.length > 1) parts.add('${levels.length} Seviye');

        final skinItem = SkinItem(
          uuid: _str(sObj, 'uuid'),
          name: sName,
          iconUrl: bestIcon,
          priceText: isOwned ? 'Sahip' : 'İncele',
          subText: parts.join(' • '),
          isSkin: true,
        );

        final contentTierUuid = _str(sObj, 'contentTierUuid');
        final isLimited = limitedWords.any((w) => lowerName.contains(w));
        final canAppearInStore =
            contentTierUuid.isNotEmpty && !isFromContract && !isLimited;

        skinEntries.add(
          WeaponSkinEntry(
            skinItem: skinItem,
            fullDetails: SkinFullDetails(
              name: sName,
              chromas: chromas,
              levels: levels,
            ),
            isOwned: isOwned,
            contentTierUuid: contentTierUuid,
            canAppearInStore: canAppearInStore,
            themeUuid: themeUuid,
          ),
        );
      }

      skinEntries.sort((a, b) {
        if (a.isOwned != b.isOwned) return a.isOwned ? -1 : 1;
        return a.skinItem.name.compareTo(b.skinItem.name);
      });

      ordered.add(
        _OrderedWeapon(
          catInfo.$2,
          WeaponItem(
            uuid: wUuid,
            name: wName,
            categoryName: catInfo.$1,
            defaultIconUrl: wIcon,
            equippedIconUrl: equippedIconUrl,
            ownedCount: skinEntries.where((e) => e.isOwned).length,
            skins: skinEntries,
          ),
        ),
      );
    }

    final cardsStr = await cardsFuture;
    if (cardsStr != null) {
      final cardsArr = _list(jsonDecode(cardsStr) as JsonMap, 'data');
      final entries = <WeaponSkinEntry>[];
      var equippedIcon = '';
      for (final c in cardsArr) {
        final cObj = c as JsonMap;
        final cUuid = _str(cObj, 'uuid');
        final cName = _str(cObj, 'displayName');
        final wideArt = _str(cObj, 'wideArt', _str(cObj, 'displayIcon'));
        final largeArt = _str(cObj, 'largeArt', wideArt);
        final isEquipped = cUuid == data.equippedCardId;
        final isOwned = data.ownedCardIds.contains(cUuid) || isEquipped;
        if (isEquipped) equippedIcon = wideArt;
        entries.add(
          WeaponSkinEntry(
            skinItem: SkinItem(
              uuid: cUuid,
              name: cName,
              iconUrl: wideArt,
              priceText: isEquipped ? 'Kuşanıldı' : (isOwned ? 'Sahip' : 'İncele'),
              subText: 'Oyuncu Kartı',
              isSkin: true,
            ),
            fullDetails: SkinFullDetails(
              name: cName,
              chromas: [
                SkinChroma(
                  name: cName,
                  iconUrl: largeArt,
                  swatchUrl: '',
                  videoUrl: '',
                  rpCost: 0,
                ),
              ],
              levels: const [],
            ),
            isOwned: isOwned,
          ),
        );
      }
      entries.sort((a, b) {
        if (a.isOwned != b.isOwned) return a.isOwned ? -1 : 1;
        return a.skinItem.name.compareTo(b.skinItem.name);
      });
      ordered.add(
        _OrderedWeapon(
          8,
          WeaponItem(
            uuid: 'player_cards',
            name: 'Oyuncu Kartları',
            categoryName: 'KİŞİSELLEŞTİRME',
            defaultIconUrl: entries.isNotEmpty ? entries.first.skinItem.iconUrl : '',
            equippedIconUrl: equippedIcon,
            ownedCount: entries.where((e) => e.isOwned).length,
            skins: entries,
          ),
        ),
      );
    }

    final titlesStr = await titlesFuture;
    if (titlesStr != null) {
      final titlesArr = _list(jsonDecode(titlesStr) as JsonMap, 'data');
      final entries = <WeaponSkinEntry>[];
      for (final t in titlesArr) {
        final tObj = t as JsonMap;
        final tUuid = _str(tObj, 'uuid');
        final tText = _str(tObj, 'titleText');
        if (tText.isEmpty) continue;
        final tDisplay = _str(tObj, 'displayName');
        final isEquipped = tUuid == data.equippedTitleId;
        final isOwned = data.ownedTitleIds.contains(tUuid) || isEquipped;
        entries.add(
          WeaponSkinEntry(
            skinItem: SkinItem(
              uuid: tUuid,
              name: tText,
              iconUrl: '',
              priceText: isEquipped ? 'Kuşanıldı' : (isOwned ? 'Sahip' : 'Kilitli'),
              subText: tDisplay != tText ? tDisplay : 'Unvan',
              isSkin: false,
            ),
            fullDetails: SkinFullDetails(
              name: tText,
              chromas: const [],
              levels: const [],
            ),
            isOwned: isOwned,
          ),
        );
      }
      entries.sort((a, b) {
        if (a.isOwned != b.isOwned) return a.isOwned ? -1 : 1;
        return a.skinItem.name.compareTo(b.skinItem.name);
      });
      ordered.add(
        _OrderedWeapon(
          9,
          WeaponItem(
            uuid: 'player_titles',
            name: 'Unvanlar',
            categoryName: 'KİŞİSELLEŞTİRME',
            defaultIconUrl: '',
            equippedIconUrl: '',
            ownedCount: entries.where((e) => e.isOwned).length,
            skins: entries,
          ),
        ),
      );
    }

    final spraysStr = await spraysFuture;
    if (spraysStr != null) {
      final spraysArr = _list(jsonDecode(spraysStr) as JsonMap, 'data');
      final entries = <WeaponSkinEntry>[];
      var equippedIcon = '';
      for (final sp in spraysArr) {
        final spObj = sp as JsonMap;
        final spUuid = _str(spObj, 'uuid');
        final spName = _str(spObj, 'displayName');
        final icon = _str(
          spObj,
          'fullTransparentIcon',
          _str(spObj, 'fullIcon', _str(spObj, 'displayIcon')),
        );
        final isEquipped = data.equippedSprayIds.contains(spUuid);
        final isOwned = data.ownedSprayIds.contains(spUuid) || isEquipped;
        if (isEquipped && equippedIcon.isEmpty && icon.isNotEmpty) {
          equippedIcon = icon;
        }
        entries.add(
          WeaponSkinEntry(
            skinItem: SkinItem(
              uuid: spUuid,
              name: spName,
              iconUrl: icon,
              priceText: isEquipped ? 'Kuşanıldı' : (isOwned ? 'Sahip' : 'İncele'),
              subText: 'Sprey',
              isSkin: true,
            ),
            fullDetails: SkinFullDetails(
              name: spName,
              chromas: [
                SkinChroma(
                  name: spName,
                  iconUrl: icon,
                  swatchUrl: '',
                  videoUrl: '',
                  rpCost: 0,
                ),
              ],
              levels: const [],
            ),
            isOwned: isOwned,
          ),
        );
      }
      entries.sort((a, b) {
        if (a.isOwned != b.isOwned) return a.isOwned ? -1 : 1;
        return a.skinItem.name.compareTo(b.skinItem.name);
      });
      final defaultIcon = entries
          .where((e) => e.skinItem.iconUrl.isNotEmpty)
          .map((e) => e.skinItem.iconUrl)
          .fold('', (prev, cur) => prev.isEmpty ? cur : prev);
      ordered.add(
        _OrderedWeapon(
          10,
          WeaponItem(
            uuid: 'sprays',
            name: 'Spreyler',
            categoryName: 'KİŞİSELLEŞTİRME',
            defaultIconUrl: defaultIcon,
            equippedIconUrl: equippedIcon,
            ownedCount: entries.where((e) => e.isOwned).length,
            skins: entries,
          ),
        ),
      );
    }

    final buddiesStr = await buddiesFuture;
    if (buddiesStr != null) {
      final buddiesArr = _list(jsonDecode(buddiesStr) as JsonMap, 'data');
      final entries = <WeaponSkinEntry>[];
      var equippedIcon = '';
      for (final b in buddiesArr) {
        final bObj = b as JsonMap;
        final bUuid = _str(bObj, 'uuid');
        final bName = _str(bObj, 'displayName');
        final icon = _str(bObj, 'displayIcon');
        var isOwned = data.ownedBuddyIds.contains(bUuid);
        var isEquipped = data.equippedBuddyIds.contains(bUuid);
        for (final lv in _list(bObj, 'levels')) {
          final lvlUuid = _str(lv as JsonMap, 'uuid');
          if (data.ownedBuddyIds.contains(lvlUuid)) isOwned = true;
          if (data.equippedBuddyIds.contains(lvlUuid)) isEquipped = true;
        }
        if (isEquipped) isOwned = true;
        if (isEquipped && equippedIcon.isEmpty && icon.isNotEmpty) {
          equippedIcon = icon;
        }
        entries.add(
          WeaponSkinEntry(
            skinItem: SkinItem(
              uuid: bUuid,
              name: bName,
              iconUrl: icon,
              priceText: isEquipped ? 'Kuşanıldı' : (isOwned ? 'Sahip' : 'İncele'),
              subText: 'Silah Uğuru',
              isSkin: true,
            ),
            fullDetails: SkinFullDetails(
              name: bName,
              chromas: [
                SkinChroma(
                  name: bName,
                  iconUrl: icon,
                  swatchUrl: '',
                  videoUrl: '',
                  rpCost: 0,
                ),
              ],
              levels: const [],
            ),
            isOwned: isOwned,
          ),
        );
      }
      entries.sort((a, b) {
        if (a.isOwned != b.isOwned) return a.isOwned ? -1 : 1;
        return a.skinItem.name.compareTo(b.skinItem.name);
      });
      final defaultIcon = entries
          .where((e) => e.skinItem.iconUrl.isNotEmpty)
          .map((e) => e.skinItem.iconUrl)
          .fold('', (prev, cur) => prev.isEmpty ? cur : prev);
      ordered.add(
        _OrderedWeapon(
          11,
          WeaponItem(
            uuid: 'buddies',
            name: 'Silah Uğurları',
            categoryName: 'KİŞİSELLEŞTİRME',
            defaultIconUrl: defaultIcon,
            equippedIconUrl: equippedIcon,
            ownedCount: entries.where((e) => e.isOwned).length,
            skins: entries,
          ),
        ),
      );
    }

    ordered.sort((a, b) => a.order.compareTo(b.order));
    return ordered.map((e) => e.weapon).toList();
  }

  Future<List<SkinSetItem>> getAllSkinSets(List<WeaponItem> weapons) async {
    final themesFuture = _fetchWithDiskCache(
      'themes_all',
      'https://valorant-api.com/v1/themes?language=all',
    );
    final bundlesFuture = _fetchWithDiskCache(
      'bundles_tr',
      'https://valorant-api.com/v1/bundles?language=tr-TR',
    );

    final themesStr = await themesFuture;
    if (themesStr == null) return [];
    final bundlesStr = await bundlesFuture;

    final bundleBannerByName = <String, String>{};
    if (bundlesStr != null) {
      final bundlesArr = _list(jsonDecode(bundlesStr) as JsonMap, 'data');
      for (final b in bundlesArr) {
        final bObj = b as JsonMap;
        final bName = _str(bObj, 'displayName').trim().toLowerCase();
        final banner = _str(bObj, 'displayIcon', _str(bObj, 'displayIcon2'));
        if (bName.isNotEmpty && banner.isNotEmpty) {
          bundleBannerByName[bName] = banner;
        }
      }
    }

    const nonWeaponIds = {
      'player_cards',
      'player_titles',
      'sprays',
      'buddies',
    };
    final skinsByTheme = <String, List<WeaponSkinEntry>>{};
    for (final w in weapons) {
      if (nonWeaponIds.contains(w.uuid)) continue;
      for (final s in w.skins) {
        if (s.themeUuid.isEmpty) continue;
        skinsByTheme.putIfAbsent(s.themeUuid, () => []).add(s);
      }
    }

    final themesArr = _list(jsonDecode(themesStr) as JsonMap, 'data');
    final sets = <SkinSetItem>[];

    for (final t in themesArr) {
      final tObj = t as JsonMap;
      final tUuid = _str(tObj, 'uuid');
      final themeSkins = skinsByTheme[tUuid];
      if (themeSkins == null || themeSkins.isEmpty) continue;

      final nameObj = _map(tObj, 'displayName');
      final trName = _str(nameObj, 'tr-TR', _str(nameObj, 'en-US'));
      if (trName.isEmpty) continue;
      final enName = _str(nameObj, 'en-US', trName);

      if (trName.toLowerCase() == 'standart' ||
          enName.toLowerCase() == 'standard') {
        continue;
      }

      var banner = bundleBannerByName[trName.trim().toLowerCase()] ?? '';
      if (banner.isEmpty) {
        banner = _str(tObj, 'displayIcon');
      }
      if (banner.isEmpty) {
        for (final s in themeSkins) {
          if (s.skinItem.iconUrl.isNotEmpty) {
            banner = s.skinItem.iconUrl;
            break;
          }
        }
      }

      final tierCounts = <String, int>{};
      for (final s in themeSkins) {
        if (s.contentTierUuid.isEmpty) continue;
        tierCounts[s.contentTierUuid] =
            (tierCounts[s.contentTierUuid] ?? 0) + 1;
      }
      var mainTier = '';
      var maxCount = 0;
      tierCounts.forEach((k, v) {
        if (v > maxCount) {
          maxCount = v;
          mainTier = k;
        }
      });

      final sortedSkins = List<WeaponSkinEntry>.from(themeSkins)
        ..sort((a, b) {
          if (a.isOwned != b.isOwned) return a.isOwned ? -1 : 1;
          return a.skinItem.name.compareTo(b.skinItem.name);
        });

      sets.add(
        SkinSetItem(
          themeUuid: tUuid,
          name: trName,
          englishName: enName,
          bannerUrl: banner,
          contentTierUuid: mainTier,
          skins: sortedSkins,
        ),
      );
    }

    sets.sort((a, b) => a.name.compareTo(b.name));
    return sets;
  }

  Future<List<KillSoundItem>> getSetKillSounds(String englishName) async {
    final cached = _cachedKillSounds[englishName];
    if (cached != null) return cached;

    final cleanBase = englishName
        .replaceAll(RegExp(r'\s*(//)?\s*2\.0$'), '')
        .replaceAll(RegExp(r'\s*(//)?\s*3\.0$'), '')
        .replaceAll(':', '')
        .replaceAll("'", '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');

    const suffixLabels = [
      ('Kill_1', '1. Kill Sesi'),
      ('Kill_2', '2. Kill Sesi'),
      ('Kill_3', '3. Kill Sesi'),
      ('Kill_4', '4. Kill Sesi'),
      ('Kill_5', '5. Kill (Bela)'),
      ('Kill_Successive', 'Arka Arkaya (1-5)'),
    ];

    final resultMap = <String, String>{};
    final titlesParam = suffixLabels
        .map((e) => 'File:${cleanBase}_${e.$1}.mp3')
        .join('|');

    try {
      final directUri = Uri.https('valorant.fandom.com', '/api.php', {
        'action': 'query',
        'titles': titlesParam,
        'prop': 'imageinfo',
        'iiprop': 'url',
        'format': 'json',
      });

      final resp = await _client.get(
        directUri,
        headers: const {'User-Agent': 'Mozilla/5.0 (Mobile)'},
      );
      if (resp.statusCode == 200) {
        final query = _map(jsonDecode(resp.body) as JsonMap, 'query');
        final pages = _map(query, 'pages');
        for (final val in pages.values) {
          if (val is! JsonMap) continue;
          final title = _str(val, 'title').toLowerCase();
          final info = _list(val, 'imageinfo');
          if (info.isEmpty) continue;
          final fileUrl = _str(info[0] as JsonMap, 'url');
          if (fileUrl.isEmpty) continue;
          for (final entry in suffixLabels) {
            final sLow = entry.$1.toLowerCase();
            if (title.contains(sLow.replaceAll('_', ' ')) ||
                title.contains(sLow)) {
              resultMap[entry.$1] = fileUrl;
            }
          }
        }
      }
    } catch (_) {}

    if (resultMap.isEmpty) {
      final firstWord = cleanBase.split('_').first;
      if (firstWord.length >= 3) {
        try {
          final searchUri = Uri.https('valorant.fandom.com', '/api.php', {
            'action': 'query',
            'list': 'allimages',
            'aiprefix': firstWord,
            'ailimit': '50',
            'format': 'json',
          });
          final resp = await _client.get(
            searchUri,
            headers: const {'User-Agent': 'Mozilla/5.0 (Mobile)'},
          );
          if (resp.statusCode == 200) {
            final query = _map(jsonDecode(resp.body) as JsonMap, 'query');
            final images = _list(query, 'allimages');
            final normalizedTarget = cleanBase.replaceAll('_', '').toLowerCase();
            for (final img in images) {
              final imgMap = img as JsonMap;
              final name = _str(imgMap, 'name');
              final fileUrl = _str(imgMap, 'url');
              if (!name.toLowerCase().endsWith('.mp3')) continue;
              final normalizedName = name.replaceAll('_', '').toLowerCase();
              if (!normalizedName.startsWith(normalizedTarget)) continue;
              for (final entry in suffixLabels) {
                if (name.toLowerCase().contains(entry.$1.toLowerCase()) &&
                    fileUrl.isNotEmpty) {
                  resultMap.putIfAbsent(entry.$1, () => fileUrl);
                }
              }
            }
          }
        } catch (_) {}
      }
    }

    final ordered = <KillSoundItem>[];
    for (final entry in suffixLabels) {
      final url = resultMap[entry.$1];
      if (url != null) {
        ordered.add(KillSoundItem(label: entry.$2, url: url));
      }
    }

    _cachedKillSounds[englishName] = ordered;
    return ordered;
  }

  Future<JsonMap> _fetchStorefront(
      String accessToken,
      String entitlementsToken,
      String puuid,
      String clientVersion,
      ) async {
    final resp = await _client.post(
      Uri.parse('https://pd.eu.a.pvp.net/store/v3/storefront/$puuid'),
      headers: {
        'Authorization': 'Bearer $accessToken',
        'X-Riot-Entitlements-JWT': entitlementsToken,
        'X-Riot-ClientPlatform': _clientPlatform,
        'X-Riot-ClientVersion': clientVersion,
        'Content-Type': 'application/json',
      },
      body: '{}',
    );
    if (resp.statusCode != 200) {
      throw Exception('Mağaza hatası: HTTP ${resp.statusCode}');
    }
    return jsonDecode(resp.body) as JsonMap;
  }

  Future<WalletInfo> _getWallet(
      String accessToken,
      String entitlementsToken,
      String puuid,
      String clientVersion,
      ) async {
    final resp = await _client.get(
      Uri.parse('https://pd.eu.a.pvp.net/store/v1/wallet/$puuid'),
      headers: {
        'Authorization': 'Bearer $accessToken',
        'X-Riot-Entitlements-JWT': entitlementsToken,
        'X-Riot-ClientPlatform': _clientPlatform,
        'X-Riot-ClientVersion': clientVersion,
      },
    );
    if (resp.statusCode != 200) {
      return const WalletInfo(vp: 0, rp: 0, kc: 0);
    }
    final decoded = jsonDecode(resp.body) as JsonMap;
    final balances = _map(decoded, 'Balances');
    return WalletInfo(
      vp: _int(balances, _vpCurrencyId),
      rp: _int(balances, _rpCurrencyId),
      kc: _int(balances, _kcCurrencyId),
    );
  }

  Future<String> _getEntitlementsToken(String accessToken) async {
    final resp = await _client.post(
      Uri.parse('https://entitlements.auth.riotgames.com/api/token/v1'),
      headers: {
        'Authorization': 'Bearer $accessToken',
        'Content-Type': 'application/json',
      },
      body: '{}',
    );
    if (resp.statusCode != 200) {
      throw Exception('Entitlements hatası: HTTP ${resp.statusCode}');
    }
    final decoded = jsonDecode(resp.body) as JsonMap;
    return _str(decoded, 'entitlements_token');
  }

  Future<String> _getPuuid(String accessToken) async {
    final resp = await _client.get(
      Uri.parse('https://auth.riotgames.com/userinfo'),
      headers: {'Authorization': 'Bearer $accessToken'},
    );
    if (resp.statusCode != 200) {
      throw Exception('Userinfo hatası: HTTP ${resp.statusCode}');
    }
    final decoded = jsonDecode(resp.body) as JsonMap;
    return _str(decoded, 'sub');
  }

  Future<String> _getClientVersion() async {
    final raw = await _fetchWithDiskCache(
      'client_version',
      'https://valorant-api.com/v1/version',
      maxAgeHours: 6,
    );
    if (raw == null) return 'release-09.10-shipping-10-2967128';
    final decoded = jsonDecode(raw) as JsonMap;
    final data = _map(decoded, 'data');
    return _str(data, 'riotClientVersion', 'release-09.10-shipping-10-2967128');
  }

  Future<_NameIcon> _getSkinDetails(String skinLevelUuid) async {
    final raw = await _fetchWithDiskCache(
      'skinlvl_$skinLevelUuid',
      'https://valorant-api.com/v1/weapons/skinlevels/$skinLevelUuid?language=tr-TR',
      maxAgeHours: 168,
    );
    if (raw == null) return const _NameIcon('Bilinmeyen Skin', '');
    final decoded = jsonDecode(raw) as JsonMap;
    final data = _map(decoded, 'data');
    return _NameIcon(
      _str(data, 'displayName', 'Bilinmeyen Skin'),
      _str(data, 'displayIcon'),
    );
  }

  Future<_NameIcon> _getBundleDetails(String bundleUuid) async {
    final raw = await _fetchWithDiskCache(
      'bundle_$bundleUuid',
      'https://valorant-api.com/v1/bundles/$bundleUuid?language=tr-TR',
      maxAgeHours: 168,
    );
    if (raw == null) return const _NameIcon('Vitrin Paketi', '');
    final decoded = jsonDecode(raw) as JsonMap;
    final data = _map(decoded, 'data');
    return _NameIcon(
      _str(data, 'displayName', 'Vitrin Paketi'),
      _str(data, 'displayIcon'),
    );
  }

  Future<_AccessoryMeta> _getAccessoryDetails(
      String itemTypeId,
      String itemId,
      ) async {
    String endpoint;
    String label;
    switch (itemTypeId) {
      case 'd5f120f8-ff8c-4aac-92ea-f2b5acbe9475':
        endpoint = 'sprays/$itemId';
        label = 'Sprey';
        break;
      case '3f296c07-64c3-494c-923b-fe692a4fa1bd':
        endpoint = 'playercards/$itemId';
        label = 'Oyuncu Kartı';
        break;
      case 'dd3bf334-87f3-40bd-b043-682a57a8dc3a':
        endpoint = 'buddies/levels/$itemId';
        label = 'Silah Uğuru';
        break;
      case 'de7caa6b-adf7-4588-bbd1-143831e786c6':
        endpoint = 'playertitles/$itemId';
        label = 'Unvan';
        break;
      default:
        return const _AccessoryMeta('Aksesuar', '', 'Diğer');
    }

    final raw = await _fetchWithDiskCache(
      'acc_$itemId',
      'https://valorant-api.com/v1/$endpoint?language=tr-TR',
      maxAgeHours: 168,
    );
    if (raw == null) return _AccessoryMeta('Bilinmeyen $label', '', label);
    final decoded = jsonDecode(raw) as JsonMap;
    final data = _map(decoded, 'data');

    final name = label == 'Unvan'
        ? _str(data, 'titleText', _str(data, 'displayName', 'Unvan'))
        : _str(data, 'displayName', label);

    String icon;
    if (label == 'Sprey') {
      icon = _str(data, 'fullTransparentIcon', _str(data, 'displayIcon'));
    } else if (label == 'Oyuncu Kartı') {
      icon = _str(data, 'wideArt', _str(data, 'displayIcon'));
    } else {
      icon = _str(data, 'displayIcon');
    }

    return _AccessoryMeta(name, icon, label);
  }
}
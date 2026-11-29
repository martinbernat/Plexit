// Storage double preserves copy-on-read/write semantics without user data.
(:test)
class PlaylistRecordProbe extends PlaylistRecordStore {
    var values = {};
    var failAfter = -1;
    function initialize() { PlaylistRecordStore.initialize("test-playlist", "test-ids"); }
    function copyValue(value) {
        if (value instanceof Toybox.Lang.Dictionary) { return Plexit.Utils.copy(value); }
        if (value instanceof Toybox.Lang.Array) { return value.slice(0, null); }
        return value;
    }
    function read(storageKey) { return copyValue(values[storageKey]); }
    function erase(storageKey) { values.remove(storageKey); }
    function write(storageKey, value) {
        if (failAfter == 0) { return false; }
        if (failAfter > 0) { failAfter -= 1; }
        values[storageKey] = copyValue(value);
        return true;
    }
}

(:test)
function playlistRecordsRoundTripLargeMembershipAndSeparateRecords(logger) {
    var store = new PlaylistRecordProbe();
    var songs = [];
    for (var i = 0; i < 505; i += 1) { songs.add(i.toString()); }
    var a = new Playlist({"id" => "a", "songs" => songs});
    var b = new Playlist({"id" => "b", "songs" => ["shared"]});
    if (!store.save(a) || !store.save(b)) { return false; }
    var loaded = store.get("a");
    var bounded = true;
    var vals = store.values.values();
    for (var i = 0; i < vals.size(); i += 1) {
        if ((vals[i] instanceof Toybox.Lang.Array) && (vals[i].size() > 50)) { bounded = false; }
    }
    var ok = (loaded["songs"].size() == 505) && loaded["songs"][504].equals("504")
        && (store.getIds().size() == 2) && bounded;
    store.remove(a);
    return ok && (store.get("a") == null) && store.get("b")["songs"][0].equals("shared");
}

(:test)
function playlistRecordsKeepCommittedMembershipWhenBlockOrHeaderWriteFails(logger) {
    var store = new PlaylistRecordProbe();
    store.save(new Playlist({"id" => "a", "songs" => ["old"]}));
    var songs = [];
    for (var i = 0; i < 120; i += 1) { songs.add(i.toString()); }
    var changed = new Playlist({"id" => "a", "songs" => songs});
    store.failAfter = 1;
    var blockFailure = !store.save(changed) && store.get("a")["songs"][0].equals("old");
    store.failAfter = 3;
    var headerFailure = !store.save(changed) && store.get("a")["songs"][0].equals("old");
    store.failAfter = -1;
    return blockFailure && headerFailure && store.save(changed)
        && (store.get("a")["songs"].size() == 120);
}

(:test)
function playlistMigrationRetriesFailedWritesAndKeepsCommittedRecords(logger) {
    var previousStore = PlaylistStore.d_store;
    var previousLegacy = Toybox.Application.Storage.getValue(Plexit.Storage.PLAYLISTS);
    var store = new PlaylistRecordProbe();
    var ok = false;
    try {
        PlaylistStore.d_store = store;
        var legacy = {
            "a" => {"id" => "a", "songs" => ["old-a"], "local" => true},
            "b" => {"id" => "b", "songs" => ["old-b"], "local" => true}
        };
        Toybox.Application.Storage.setValue(Plexit.Storage.PLAYLISTS, legacy);
        store.failAfter = 0;
        PlaylistStore.migrate();
        var retained = Toybox.Application.Storage.getValue(Plexit.Storage.PLAYLISTS) != null;
        store.failAfter = -1;
        // A record committed before interruption must win over its legacy copy.
        store.save(new Playlist({"id" => "a", "songs" => ["new-a"], "local" => true}));
        PlaylistStore.migrate();
        PlaylistStore.migrate();
        ok = retained && (Toybox.Application.Storage.getValue(Plexit.Storage.PLAYLISTS) == null)
            && (store.getIds().size() == 2)
            && store.get("a")["songs"][0].equals("new-a")
            && store.get("b")["songs"][0].equals("old-b");
    } catch (error) { logger.debug(error.toString()); }
    PlaylistStore.d_store = previousStore;
    if (previousLegacy == null) { Toybox.Application.Storage.deleteValue(Plexit.Storage.PLAYLISTS); }
    else { Toybox.Application.Storage.setValue(Plexit.Storage.PLAYLISTS, previousLegacy); }
    return ok;
}

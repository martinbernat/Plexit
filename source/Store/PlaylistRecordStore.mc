using Toybox.Application;
using Toybox.Lang;

// Playlist metadata commits only after all membership blocks are written.
// Two banks preserve the previous committed membership if a write fails.
class PlaylistRecordStore {
    private var d_prefix;
    private var d_idsKey;
    function initialize(prefix, idsKey) {
        d_prefix = prefix.toString() + ":";
        d_idsKey = idsKey;
    }
    function key(id) { return d_prefix + id.toString(); }
    function getIds() {
        var ids = read(d_idsKey);
        return (ids instanceof Lang.Array) ? ids : [];
    }
    function readHeader(id) { return read(key(id)); }
    function get(id) {
        if (id == null) { return null; }
        var value = readHeader(id);
        if (!(value instanceof Lang.Dictionary)) { return null; }
        var songs = [];
        for (var i = 0; i < value["blocks"]; i += 1) {
            var block = read(blockKey(id, value["bank"], i));
            // Never expose a damaged membership as a successful empty playlist.
            if (!(block instanceof Lang.Array)) { return null; }
            songs.addAll(block);
        }
        value["songs"] = songs;
        return value;
    }
    function blockKey(id, bank, index) {
        return key(id) + ":" + bank + ":" + index;
    }
    function read(storageKey) { return Application.Storage.getValue(storageKey); }
    function erase(storageKey) { Application.Storage.deleteValue(storageKey); }
    function write(storageKey, value) {
        try { Application.Storage.setValue(storageKey, value); }
        catch (error instanceof Lang.StorageFullException) { return false; }
        return true;
    }
    function save(playlist) {
        var id = playlist.id();
        if (id == null) { return false; }
        var value = playlist.toStorage();
        var songs = value["songs"];
        value.remove("songs");
        var old = readHeader(id);
        var bank = (old == null) ? 0 : (1 - old["bank"]);
        var count = ((songs.size() + 49) / 50).toNumber();
        for (var i = 0; i < count; i += 1) {
            var end = (i + 1) * 50;
            if (end > songs.size()) { end = songs.size(); }
            if (!write(blockKey(id, bank, i), songs.slice(i * 50, end))) { return false; }
        }
        // Add to the index before committing. An interrupted first save may
        // leave an indexed missing header, but cannot hide a committed record.
        var ids = getIds();
        if (ids.indexOf(id) < 0) {
            ids.add(id);
            if (!write(d_idsKey, ids)) { return false; }
        }
        value["bank"] = bank;
        value["blocks"] = count;
        if (!write(key(id), value)) { return false; }
        if (old != null) {
            for (var i = 0; i < old["blocks"]; i += 1) {
                erase(blockKey(id, old["bank"], i));
            }
        }
        return true;
    }
    function remove(playlist) {
        var id = playlist.id();
        var old = readHeader(id);
        var ids = getIds();
        ids.remove(id);
        if (!write(d_idsKey, ids)) { return false; }
        erase(key(id));
        if (old != null) {
            for (var i = 0; i < old["blocks"]; i += 1) {
                erase(blockKey(id, old["bank"], i));
            }
        }
        return true;
    }
}

using Plexit.Storage;
using Toybox.Application;
using Toybox.Lang;
using Toybox.System;

module PlaylistStore {
    var d_store = new PlaylistRecordStore(Storage.PLAYLIST_PREFIX, Storage.PLAYLIST_IDS);

    // No full-library mirror: each read sees the latest native view context.
    function get(id) { return d_store.get(id); }
    function getIds() { return d_store.getIds(); }
    function save(playlist) { return d_store.save(playlist); }
    function remove(playlist) { return d_store.remove(playlist); }
    function reload() {}
    function reset() {}

    function migrate() {
        var legacy = Application.Storage.getValue(Storage.PLAYLISTS);
        if (!(legacy instanceof Lang.Dictionary)) { return; }
        var ids = legacy.keys();
        var success = true;
        for (var i = 0; i < ids.size(); i += 1) {
            var value = legacy[ids[i]];
            if ((value instanceof Lang.Dictionary) && (value["id"] != null)) {
                // A completed record wins if migration was interrupted earlier.
                if (d_store.readHeader(value["id"]) == null) {
                    success = d_store.save(new Playlist(value)) && success;
                }
            }
        }
        if (success) { Application.Storage.deleteValue(Storage.PLAYLISTS); }
        Plexit.Utils.log("Playlist storage migration: success=" + success
            + ", records=" + ids.size());
    }

    function debugState(context) {
        var ids = getIds();
        var localCount = 0;
        for (var i = 0; i < ids.size(); i += 1) {
            var value = get(ids[i]);
            if ((value != null) && (value["local"] == true)) {
                localCount += 1;
                Plexit.Utils.log("PlaylistStore[" + context + "]: local id=" + value["id"]
                    + ", synced=" + value["synced"]);
            }
        }
        Plexit.Utils.log("PlaylistStore[" + context + "]: total=" + ids.size()
            + ", local=" + localCount);
    }
}

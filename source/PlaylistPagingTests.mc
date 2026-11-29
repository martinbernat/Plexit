// No persistent fixtures: exercise page boundaries using in-memory saves.
(:test)
class PlaylistPageProbe extends IPlaylist {
    var writesSucceed = true;
    function initialize() {
        Playlist.initialize({"id" => "paging-test"});
        d_songs = ["old-song"];
    }
    function beginStoreBatch() {}
    function endStoreBatch() { return writesSucceed; }
    function save() { return true; }
}

(:test)
function playlistPagingKeepsOldSongsUntilFinalPage(logger) {
    var playlist = new PlaylistPageProbe();
    playlist.beginUpdate([], true);
    playlist.setUpdatePage([], false);
    var waiting = playlist.updateBatch();
    var preserved = playlist.songs().size() == 1;
    playlist.setUpdatePage([], true);
    var complete = playlist.updateBatch();
    return (waiting == 2) && preserved && (complete == 1)
        && (playlist.songs().size() == 0);
}

(:test)
function playlistPagingDoesNotAdvanceAfterFailedFlush(logger) {
    var playlist = new PlaylistPageProbe();
    playlist.beginUpdate([], true);
    playlist.setUpdatePage([], false);
    playlist.writesSucceed = false;
    return (playlist.updateBatch() == -1) && (playlist.songs().size() == 1);
}

(:test)
function playlistPagingBoundsWorkAndReleasesProcessedMetadata(logger) {
    var playlist = new PlaylistPageProbe();
    var songs = [];
    for (var i = 0; i < 25; i += 1) { songs.add(new Song({})); }
    playlist.beginUpdate([], true);
    playlist.setUpdatePage(songs, false);
    var first = playlist.updateBatch();
    var bounded = (songs[0] == null) && (songs[9] == null) && (songs[10] != null);
    var second = playlist.updateBatch();
    var third = playlist.updateBatch();
    return (first == 0) && bounded && (second == 0) && (third == 2)
        && (songs[24] == null) && (playlist.songs().size() == 1);
}

using Toybox.System;
using Toybox.Application;

class Playlist {
	
	// required external playlist properties
	hidden var d_id;
	hidden var d_name = "default";
	hidden var d_subtitle = null;
	hidden var d_songCount = 0;
	
	// optional external playlist properties
	hidden var d_songs = [];		// array of song ids
		
	// required internal playlist properties
	hidden var d_time = 0;			// total playing time of the playlist in seconds
	
	hidden var d_remote = false; 	// true if metadata remotely available (according to last check)
	hidden var d_metadataSynced = false;
	hidden var d_synced = false;	// true if no songs failed during sync -> or track by date last synced?
	
	hidden var d_linked = false;	// true if all songs are referenced in their refCount
	hidden var d_local = false;		// true if should be locally available, false if should not

	
	function initialize(storage) {
		d_id = storage["id"];
		fromStorage(storage);
	}

	function fromStorage(storage) {		
		if (storage["name"] != null) {
			d_name = storage["name"];
		}
		if (storage["subtitle"] != null) {
			d_subtitle = storage["subtitle"];
		}
		if (storage["songCount"] != null) {
			d_songCount = storage["songCount"];
		}
		if (storage["songs"] != null) {
			d_songs = storage["songs"];
		}
		if (storage["time"] != null) {
			d_time = storage["time"];
		}
		if (storage["remote"] != null) {
			d_remote = storage["remote"];
		}
		if (storage["synced"] != null) {
			d_synced = storage["synced"];
		}
        // Older records used synced for metadata only; finalization also verifies audio.
        d_metadataSynced = (storage["metadataSynced"] != null)
            ? storage["metadataSynced"] : d_synced;
		if (storage["local"] != null) {
			d_local = storage["local"];
		}
		if (storage["linked"] != null) {
			d_linked = storage["linked"];
		}
	}
	
	function toStorage() {
		return {
			"id" => d_id,
			"name" => d_name,
			"subtitle" => d_subtitle,
			"songCount" => d_songCount,
			
			"songs" => d_songs,
			"time" => d_time,
			
			"linked" => d_linked,
			"remote" => d_remote,
			"synced" => d_synced,
            "metadataSynced" => d_metadataSynced,
			"local" => d_local,
		};
	}
	
	// getters
	function id() {
		return d_id;
	}
	
	function name() {
		return d_name;
	}

	function subtitle() {
		return d_subtitle;
	}
	
	function count() {
		return d_songCount;
	}
	
	function songs() {
		return d_songs;
	}
	
	function remote() {
		return d_remote;
	}
	
	function local() {
		return d_local;
	}
	
	function synced() {
		return d_synced;
	}
	
	function linked() {
		return d_linked;
	}
	
	function time() {
		return d_time;
	}

}
// playlist connection to store
class IPlaylist extends Playlist {
	
	// storage access
	private var d_updateMissing = null;
	private var d_updateFinal = true;
	private var d_updateSongs = null;
	private var d_updateOld = null;
	private var d_updateOrder = null;
	private var d_updateIndex = 0;
	private var d_updateTime = 0;
	private var d_updateConsume = false;
	private var d_stored = false;		// true if playlist metadata is in storage

	function initialize(id) {
		var storage = PlaylistStore.get(id);
		if (storage != null) {
			d_stored = true;
		} else {
			storage = {"id" => id};		// nothing known yet except for id
		}

		Playlist.initialize(storage);
	}

	function stored() {
		return d_stored;
	}
	
	// setters
	function addSong(id) {
		// add it to the array
		d_songs.add(id);
	}
	
	function removeSong(id) {
		return d_songs.remove(id);
	}
	
	function setTime(time) {
		// nothing to do if not changed
		if (d_time == time) {
			return false;
		}
		d_time = time;
		
		// nothing to do if not stored
		if (d_stored) {
			save();
		}
		return true;
	}
	
	function setLinked(linked) {
		// nothing to do if not changed
		if (d_linked == linked) {
			return false;
		}
		d_linked = linked;
		
		// nothing to do if not stored
		if (d_stored) {
			save();
		}
		return true;
	}
	
	function setLocal(local) {
		// nothing to do if not changed
		if (d_local == local) {
			return false;
		}
		d_local = local;
		// A changed offline selection always requires a sync. This also covers
		// removing a previously downloaded playlist.
		d_synced = false;
        d_metadataSynced = false;

		return save();		// forced save, as local
	}

	function setRemote(remote) {
		// nothing to do if not changed
		if (d_remote == remote) {
			return false;
		}
		d_remote = remote;

		// nothing to do if not stored
		if (d_stored) {
			save();
		}
		return true;
	}

    function setMetadataSynced(value) {
        d_metadataSynced = value;
        d_synced = false;
        if (d_stored) { save(); }
    }

    function refreshSyncState() {
        var complete = d_metadataSynced && d_remote && d_local;
        for (var i = 0; complete && (i < d_songs.size()); i += 1) {
            if (!SongStore.isCached(d_songs[i])) { complete = false; }
        }
        setSynced(complete);
        return complete;
    }

	function setSynced(synced) {
		// nothing to do if not changed
		if (d_synced == synced) {
			return false;
		}
		d_synced = synced;

		// nothing to do if not stored
		if (d_stored) {
			save();
		}
		return true;
	}
	
	function setName(name) {
	
		if (name == null) {
			return false;
		}
	
		// nothing to do if not changed
		if (d_name.equals(name)) {
			return false;
		}
		d_name = name;
		
		// nothing to do if not stored
		if (d_stored) {
			save();
		}
		return true;
	}

	function setSubtitle(subtitle) {
		if (d_subtitle == subtitle) {
			return false;
		}
		d_subtitle = subtitle;
		if (d_stored) {
			save();
		}
		return true;
	}

	function setCount(count) {
		// nothing to do if not changed
		if (d_songCount == count) {
			return false;
		}
		d_songCount = count;
		// nothing to do if not stored
		if (d_stored) {
			save();
		}
		return true;
	}

	// unlinks all related songs
	function unlink() {
		// nothing to do if not linked
		if (!linked()) {
			return;
		}
		
		// unlink each of the songs
		beginStoreBatch();
		for (var idx = 0; idx < d_songs.size(); ++idx) {
			var song = new ISong(d_songs[idx]);
			song.decRefCount();
		}
		endStoreBatch();
		setLinked(false);
		save();
	}
	
	// links all related songs
	function link() {
		// nothing to do if already linked
		if (linked()) {
			return;
		}
	
		// link each of the songs
		beginStoreBatch();
		for (var idx = 0; idx < d_songs.size(); ++idx) {
			var isong = new ISong(d_songs[idx]);
			isong.incRefCount();
		}
		endStoreBatch();
		setLinked(true);
		save();
	}

	function updateMeta(playlist) {
		// only single save is needed, so mark as not stored temporarily
		d_stored = false;

		// update the variables
		var changed = setName(playlist.name());
		changed |= setSubtitle(playlist.subtitle());
		changed |= setCount(playlist.count());
		changed |= setRemote(playlist.remote());
		if (changed) {
			save();
		}
		d_stored = true;
	}
	
	// Synchronous compatibility path for small callers/tests.
	function update(songs) {
		beginUpdate(songs, false);
		d_updateMissing = [];
		var missing = d_updateMissing;
		var result = 0;
		while (result == 0) { result = updateBatch(); }
		return result == 1 ? missing : null;
	}

	function beginUpdate(songs, consume) {
		d_updateMissing = null;
		d_updateFinal = true;
		d_updateSongs = songs;
		d_updateOld = d_songs.slice(0, null);
		d_updateOrder = [];
		d_updateIndex = 0;
		d_updateTime = 0;
		d_updateConsume = consume;
	}

	function setUpdatePage(songs, last) {
		d_updateSongs = songs;
		d_updateIndex = 0;
		d_updateFinal = last;
	}

	function clearUpdate() {
		d_updateMissing = null;
		d_updateSongs = null;
		d_updateOld = null;
		d_updateOrder = null;
	}

	// -1: storage failure, 0: more batch work, 1: complete, 2: next page.
	// Bound both CPU time and pending storage to ten items per callback.
	function updateBatch() {
		beginStoreBatch();
		var processed = 0;
		while ((d_updateIndex < d_updateSongs.size()) && (processed < 10)) {
			var remote = d_updateSongs[d_updateIndex];
			var songId = remote.id();
			if (songId != null) {
				var song = new ISong(songId);
				song.updateMeta(remote);
				if ((d_updateMissing != null) && linked() && (song.refId() == null)) {
					d_updateMissing.add(songId);
				}
				d_updateTime += song.time();
				d_updateOrder.add(songId);
				var existed = d_updateOld.remove(songId);
				if (!existed) { addSong(songId); }
				if (linked() && (!existed || (song.refCount() <= 0))) {
					song.incRefCount();
				}
			}
			// The provider's completed array is shared; release processed metadata.
			if (d_updateConsume) { d_updateSongs[d_updateIndex] = null; }
			d_updateIndex += 1;
			processed += 1;
		}
		while (d_updateFinal && (d_updateIndex == d_updateSongs.size())
			&& (d_updateOld.size() > 0) && (processed < 10)) {
			var removedId = d_updateOld[0];
			var removed = new ISong(removedId);
			if (linked()) { removed.decRefCount(); }
			removeSong(removedId);
			d_updateOld.remove(removedId);
			processed += 1;
		}
		var success = endStoreBatch();
		// Persist membership with each successful batch so a cancelled sync
		// does not increment references again for already committed additions.
		if (success) { success = save(); }
		if (!success) {
			Plexit.Utils.log("Playlist metadata write failed: id=" + id()
				+ ", free memory=" + Toybox.System.getSystemStats().freeMemory);
		}
		if (!success) { clearUpdate(); return -1; }
		if ((d_updateIndex < d_updateSongs.size()) || (d_updateFinal && (d_updateOld.size() > 0))) {
			return 0;
		}
		if (!d_updateFinal) { d_updateSongs = null; return 2; }
		d_songs = d_updateOrder;
		d_time = d_updateTime;
		d_songCount = d_songs.size();
		success = save();
		clearUpdate();
		return success ? 1 : -1;
	}

	function beginStoreBatch() {
		SongStore.beginBatch();
		ArtworkStore.beginBatch();
	}

	function endStoreBatch() {
		var success = SongStore.endBatch();
		return ArtworkStore.endBatch() && success;
	}
	
	// saves the playlist
	function save() {
		d_stored = PlaylistStore.save(self);
		return d_stored;
	}
	
	// safely removes the playlist from Store, 
	function remove() {
		// if still linked, unlink
		if (linked()) {
			unlink();
		}

		// if not stored, do not remove
		if (!d_stored) {
			return false;
		}

		// remove 
		d_stored = !PlaylistStore.remove(self);	
		return true;
	}
}

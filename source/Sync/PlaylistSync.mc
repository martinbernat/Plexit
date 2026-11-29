class PlaylistSync extends Deferrable {

	private var d_provider = null;
	private var d_updateTimer = null;
	private var d_streamingUpdate = false;
	private var d_receivedSongs = 0;
	private var d_iplaylist;	
	
	private var d_failed = false;	// true if anything failed
	
	private var f_progress; 		// callback on progress

	function initialize(id, progress, done, fail) {
		Deferrable.initialize(method(:sync), done, fail);		// make sync the deferred task
		
		f_progress = progress;
		
		d_iplaylist = new IPlaylist(id);
        d_provider = Plexit.Provider.forItem(id);
        d_provider.setFallback(method(:onError));
        d_provider.setProgressCallback(method(:onProgress));
	}
	
	function sync() {
        if (!isActive()) { return false; }
        if (d_iplaylist.local() && PlexServers.skipSync(PlexSource.serverId(d_iplaylist.id()))) {
            d_iplaylist.setSynced(false);
            return Deferrable.complete();
        }
		// if desired local, update playlist info
    	if (d_iplaylist.local()) {
			d_iplaylist.setMetadataSynced(false);
			d_provider.getPlaylist(d_iplaylist.id(), method(:onGetPlaylist));
			return Deferrable.defer();
   		}

    	// unlink songs if playlist not desired locally
		d_iplaylist.unlink();
		d_iplaylist.remove();
		
		return Deferrable.complete();		// indicate completed
	}
	
	function onGetPlaylist(response) {
        if (!isActive()) { return; }

		// mark first out of 2 requests done
		onProgress(50);
		
		if (response.size() == 0) {
			// A synthetic library selection is known to exist because it was
			// selected from Plex Browse. Never turn a malformed/unsupported
			// metadata response into a successful empty album or artist.
			var id = d_iplaylist.id();
			if ((id.find("album:") == 0) || (id.find("artist:") == 0)
				|| (id.find("collection:") == 0)) {
				onError(new Plexit.ApiError(Plexit.ApiError.BADRESPONSE));
				return;
			}
			// playlist not found on server
			d_iplaylist.setRemote(false);
		} else {
			// update metadata of current playlist
			d_iplaylist.updateMeta(response[0]);
		}

		// if desired locally and available remotely, make request for updating songs
    	if (d_iplaylist.remote()) {
    		d_iplaylist.link();
			d_provider.setSongPageCallback(method(:onSongPage));
    		d_provider.getPlaylistSongs(d_iplaylist.id(), method(:onGetPlaylistSongs));
    		return;
    	}
    	
		d_iplaylist.setMetadataSynced(!d_failed);	// not failed = successful sync
   		Deferrable.complete();				// set sync complete
	}
	
	function onGetPlaylistSongs(songs) {
        if (!isActive()) { return; }
		// mark 2 out of 2 requests done
		onProgress(100);

		// A non-empty remote collection must not be persisted as a successful
		// zero-song download when Plex returned an unexpected response shape.
		var playlistId = d_iplaylist.id();
		var dynamicMix = (playlistId.find("mix:") == 0);
		if (!dynamicMix && (songs.size() == 0) && (d_iplaylist.count() > 0)) {
			onError(new Plexit.ApiError(Plexit.ApiError.BADRESPONSE));
			return;
		}

		// update the playlist with remote songs
		Plexit.Utils.log("Playlist metadata update starting: id=" + playlistId
			+ ", songs=" + songs.size()
			+ ", free memory=" + Toybox.System.getSystemStats().freeMemory);
		d_iplaylist.beginUpdate(songs, true);
		scheduleUpdate();
	}

	function onSongPage(songs, last) {
		if (!isActive()) { return; }
		if (!d_streamingUpdate) {
			d_iplaylist.beginUpdate([], true);
			d_streamingUpdate = true;
		}
		d_receivedSongs += songs.size();
		if (last && (d_receivedSongs == 0) && (d_iplaylist.count() > 0)) {
			onError(new Plexit.ApiError(Plexit.ApiError.BADRESPONSE));
			return;
		}
		if (last || ((d_receivedSongs % 50) == 0)) {
		Plexit.Utils.log("Playlist page ready: id=" + d_iplaylist.id()
			+ ", received total=" + d_receivedSongs + ", last=" + last
			+ ", free memory=" + Toybox.System.getSystemStats().freeMemory);
		}
		d_iplaylist.setUpdatePage(songs, last);
		scheduleUpdate();
	}

	function scheduleUpdate() {
		d_updateTimer = new Toybox.Timer.Timer();
		d_updateTimer.start(method(:updateNextBatch), 50, false);
	}

	function requestNextPage() {
		d_updateTimer = null;
		if (!isActive()) { d_iplaylist.clearUpdate(); return; }
		d_provider.nextSongsPage();
	}

	function updateNextBatch() {
		d_updateTimer = null;
		if (!isActive()) { d_iplaylist.clearUpdate(); return; }
		var result = d_iplaylist.updateBatch();
		if (result == 0) { scheduleUpdate(); return; }
		if (result == 2) {
			d_updateTimer = new Toybox.Timer.Timer();
			d_updateTimer.start(method(:requestNextPage), 50, false);
			return;
		}
		if (result < 0) {
			Plexit.Utils.log("Playlist metadata storage write failed: " + d_iplaylist.id());
			onError(new Plexit.ApiError(Plexit.ApiError.BADRESPONSE));
			return;
		}
		onProgress(100);
		d_iplaylist.setMetadataSynced(!d_failed);
		Deferrable.complete();
	}

	// handle callback on intermediate progress
	function onProgress(progress) {
        if (!isActive()) { return; }
		f_progress.invoke(progress);
	}
    
    function onError(error) {
        if (!isActive()) { return; }
		d_iplaylist.clearUpdate();
        if ((error instanceof Plexit.GarminSdkError)
            && ((error.respCode() == Toybox.Communications.REQUEST_CANCELLED)
                || (error.respCode() == Toybox.Communications.BLE_REQUEST_CANCELLED))) {
            Deferrable.cancel(error);
            return;
        }
    	// indicate failed sync
//   	d_iplaylist.setError(error); TODO
    	d_failed = true;
	    d_iplaylist.setMetadataSynced(!d_failed);

		// 'not found' can return through api or http status codes
		var api_not_found = (error instanceof Plexit.ApiError)
						&& (error.api_type() == Plexit.ApiError.NOTFOUND);
		var http_not_found = (error instanceof Plexit.HttpError)
						&& (error.http_type() == Plexit.HttpError.NOT_FOUND);

		if (api_not_found || http_not_found) {

			// update remote status
			d_iplaylist.setRemote(false);
			Deferrable.complete();
			return;
		}

		if ((error instanceof Plexit.GarminSdkError)
			&& (error.respCode() == Communications.NETWORK_RESPONSE_TOO_LARGE)) {
			Deferrable.complete();
			return;
		}

        // A failed server must not cancel updates from the other sources.
		Deferrable.complete();
		return;
    }
}

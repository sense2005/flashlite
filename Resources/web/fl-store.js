/* FlashLite 本地库：把导入的 swf 存在 IndexedDB（手机上无需签名、无需电脑） */
(function (global) {
  var DB = 'flashlite', STORE = 'swf', VER = 1;

  function open() {
    return new Promise(function (res, rej) {
      var r = indexedDB.open(DB, VER);
      r.onupgradeneeded = function () {
        var db = r.result;
        if (!db.objectStoreNames.contains(STORE)) {
          var s = db.createObjectStore(STORE, { keyPath: 'id', autoIncrement: true });
          s.createIndex('name', 'name', { unique: false });
        }
      };
      r.onsuccess = function () { res(r.result); };
      r.onerror = function () { rej(r.error); };
    });
  }

  function tx(mode, fn) {
    return open().then(function (db) {
      return new Promise(function (res, rej) {
        var t = db.transaction(STORE, mode);
        var store = t.objectStore(STORE);
        var out = fn(store);
        t.oncomplete = function () { res(out && out.result !== undefined ? out.result : out); };
        t.onerror = function () { rej(t.error); };
        t.onabort = function () { rej(t.error); };
      });
    });
  }

  var FL = {
    list: function () {
      return tx('readonly', function (s) { return s.getAll(); }).then(function (rows) {
        return (rows || []).sort(function (a, b) { return (b.date || 0) - (a.date || 0); });
      });
    },
    add: function (file) {
      var rec = { name: file.name.replace(/\.swf$/i, ''), file: file, size: file.size, date: Date.now() };
      return tx('readwrite', function (s) { return s.add(rec); });
    },
    remove: function (id) { return tx('readwrite', function (s) { return s.delete(id); }); },
    get: function (id) {
      return tx('readonly', function (s) { return s.get(Number(id)); });
    },
    blobURL: function (id) {
      return FL.get(id).then(function (rec) {
        if (!rec) throw new Error('找不到这个文件');
        return { url: URL.createObjectURL(rec.file), name: rec.name };
      });
    },
    touch: function (id) {
      return FL.get(id).then(function (rec) {
        if (!rec) return;
        rec.date = Date.now();
        return tx('readwrite', function (s) { return s.put(rec); });
      });
    }
  };

  global.FLStore = FL;
})(window);
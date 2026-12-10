;; Port of remote_test.go. Run with: fennel remote_test.fnl

;; Resolve sibling modules relative to this script, not the cwd.
(let [script-dir (: (or (. arg 0) "") :match "^(.*)/[^/]*$")
      (ok f) (pcall require :fennel)]
  (when (and ok script-dir)
    (set f.path (.. script-dir "/?.fnl;" f.path))))

(local remote (require :remote))

(var passed 0)
(var failed 0)

(fn ok [cond msg]
  (if cond
      (set passed (+ passed 1))
      (do
        (set failed (+ failed 1))
        (io.stderr:write (.. "FAIL: " msg "\n")))))

(fn sh-output [cmd]
  (or (: (io.popen cmd) :read "*l") ""))

(fn mktemp []
  (sh-output "mktemp -d"))

(fn rmdir [dir]
  (os.execute (.. "rm -rf " (remote.shell-quote dir))))

(fn test-detect-remote-not-git []
  (let [dir (mktemp)
        (remotes err) (remote.detect-remote dir)]
    (ok (= remotes nil) "remotes should be nil for non-git dir")
    (ok (and err (err:match "^exit status %d+") true)
        (.. "unexpected error: " (tostring err)))
    (rmdir dir)))

(fn test-detect-remote-not-found []
  (let [dir (.. (mktemp) "/not_found")
        (remotes err) (remote.detect-remote dir)]
    (ok (= remotes nil) "remotes should be nil for missing dir")
    (ok (~= err nil) "error should be set")
    (rmdir (dir:match "(.*)/[^/]*"))))

(fn test-detect-remote []
  (let [dir (mktemp)
        q (remote.shell-quote dir)]
    (os.execute (.. "git -C " q " init -q"))
    (os.execute (.. "git -C " q " remote add origin git@github.com:username/repo.git"))
    (let [(remotes err) (remote.detect-remote dir)]
      (ok (= err nil) (.. "error should be nil: " (tostring err)))
      (ok (and remotes (>= (length remotes) 1)) "unexpected remotes count")
      (when (and remotes (>= (length remotes) 1))
        (ok (= (. remotes 1 :name) "origin")
            (.. "unexpected remote name: " (tostring (. remotes 1 :name))))
        (ok (= (. remotes 1 :url) "git@github.com:username/repo.git")
            (.. "unexpected remote url: " (tostring (. remotes 1 :url))))))
    (rmdir dir)))

(fn test-mangle-url []
  (let [expected "https://github.com/username/repo"]
    (each [_ input (ipairs ["git@github.com:username/repo.git"
                            "git@github.com:username/repo"
                            "http://github.com/username/repo.git"
                            "http://github.com/username/repo"
                            "https://github.com/username/repo.git"
                            "https://github.com/username/repo"
                            "git://github.com/username/repo.git"
                            "git://github.com/username/repo"])]
      (let [(u err) (remote.mangle-url input)]
        (ok (and (= u expected) (= err nil))
            (string.format "%s -> %s (err: %s)" input (tostring u)
                           (tostring err)))))
    (let [(u err) (remote.mangle-url "git@ssh.bitbucket.org:username/repo.git")]
      (ok (and (= u "https://bitbucket.org/username/repo") (= err nil))
          (string.format "ssh.bitbucket.org -> %s (err: %s)" (tostring u)
                         (tostring err))))
    (let [(u err) (remote.mangle-url "git@example.com:repo.git")]
      (ok (= u nil) "url should be nil for unsupported remote")
      (ok (= err "unsupported remote url: git@example.com:repo.git")
          (.. "unexpected error: " (tostring err))))))

(test-detect-remote-not-git)
(test-detect-remote-not-found)
(test-detect-remote)
(test-mangle-url)

(print (string.format "%d passed, %d failed" passed failed))
(os.exit (if (> failed 0) 1 0))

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

(fn mktemp []
  (: (io.popen "mktemp -d") :read "*l"))

(fn rmdir [dir]
  (os.execute (.. "rm -rf " (remote.shell-quote dir))))

(fn test-detect-remote-not-git []
  (let [dir (mktemp)
        (remotes err) (remote.detect-remote dir)]
    (ok (= remotes nil) "remotes should be nil for non-git dir")
    (ok (and err (err:match "^not a git repository"))
        (.. "unexpected error: " (tostring err)))
    (rmdir dir)))

(fn test-detect-remote-not-found []
  (let [dir (mktemp)
        (remotes err) (remote.detect-remote (.. dir "/not_found"))]
    (ok (= remotes nil) "remotes should be nil for missing dir")
    (ok (and err (err:match "^not a git repository"))
        (.. "unexpected error: " (tostring err)))
    (rmdir dir)))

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
    ;; bare repo: gitdir is the directory itself
    (let [bare (.. dir "-bare")
          qb (remote.shell-quote bare)]
      (os.execute (.. "git init -q --bare " qb))
      (os.execute (.. "git -C " qb " remote add origin git@github.com:b/r.git"))
      (let [(remotes err) (remote.detect-remote bare)]
        (ok (and remotes (= (. remotes 1 :name) "origin")
                 (= (. remotes 1 :url) "git@github.com:b/r.git"))
            (.. "unexpected bare repo remotes: " (tostring err))))
      (rmdir bare))
    ;; pushurl-only remote is still detected
    (let [pdir (.. dir "-push")
          qp (remote.shell-quote pdir)]
      (os.execute (.. "git init -q " qp))
      (os.execute (.. "git -C " qp " remote add origin git@github.com:a/b.git"))
      (os.execute (.. "git -C " qp " remote set-url --push origin git@github.com:p/q.git"))
      (let [(remotes) (remote.detect-remote pdir)]
        (ok (and remotes
                 (= (. remotes 1 :url) "git@github.com:a/b.git")
                 (= (. remotes 2 :url) "git@github.com:p/q.git"))
            "pushurl should appear as a remote"))
      (rmdir pdir))
    ;; worktree: .git is a file pointing into the main gitdir
    (let [wt (.. dir "-wt")
          qw (remote.shell-quote wt)]
      (os.execute (.. "git -C " q " -c user.email=t@t -c user.name=t"
                      " commit -q --allow-empty -m init"))
      (os.execute (.. "git -C " q " worktree add -q " qw " 2>/dev/null"))
      (let [(remotes err) (remote.detect-remote wt)]
        (ok (and remotes (= (. remotes 1 :name) "origin"))
            (.. "unexpected worktree remotes: " (tostring err))))
      (os.execute (.. "git -C " q " worktree remove --force " qw " 2>/dev/null"))
      (rmdir wt))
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
                            "git://github.com/username/repo"
                            "ssh://git@github.com/username/repo.git"
                            "ssh://github.com/username/repo"
                            "https://user@github.com/username/repo.git"
                            "https://user@github.com/username/repo"])]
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

(fn test-branch []
  (let [dir (mktemp)
        q (remote.shell-quote dir)]
    (os.execute (.. "git -C " q " init -q -b feature/foo"))
    (ok (= (remote.current-branch dir) "feature/foo")
        (.. "unexpected branch: " (tostring (remote.current-branch dir))))
    (ok (= (remote.branch-url "https://github.com/u/r" "feature/foo")
           "https://github.com/u/r/tree/feature/foo")
        "unexpected github branch url")
    (ok (= (remote.branch-url "https://bitbucket.org/u/r" "feature/foo")
           "https://bitbucket.org/u/r/branch/feature/foo")
        "unexpected bitbucket branch url")
    (rmdir dir))
  (ok (= (remote.current-branch "/nonexistent") nil)
      "branch should be nil for missing dir"))

(test-detect-remote-not-git)
(test-detect-remote-not-found)
(test-detect-remote)
(test-mangle-url)
(test-branch)

(print (string.format "%d passed, %d failed" passed failed))
(os.exit (if (> failed 0) 1 0))

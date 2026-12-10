;; Port of remote.go: detect git remotes and mangle their urls.

(fn shell-quote [s]
  (.. "'" (s:gsub "'" "'\\''") "'"))

(fn detect-remote [dir]
  "Return a list of remote tables {:name :url :type} for the git repo at DIR,
   or nil plus an error message."
  (let [fh (io.popen (.. "git -C " (shell-quote dir) " remote -v"))
        remotes []]
    (each [line (fh:lines)]
      (let [(name url typ) (line:match "^(%S+)%s*(%S+)%s*%((%S+)%)")]
        (when name
          (table.insert remotes {:name name :url url :type typ}))))
    (let [(ok _ code) (fh:close)]
      (if ok
          remotes
          (values nil (.. "exit status " (tostring (or code "?"))))))))

(local host-aliases {"ssh.bitbucket.org" "bitbucket.org"})

(fn create-url [host user repo]
  (string.format "https://%s/%s/%s" (or (. host-aliases host) host) user repo))

(fn current-branch [dir]
  "Return the current branch name for the repo at DIR, or nil."
  (let [fh (io.popen (.. "git -C " (shell-quote dir)
                         " symbolic-ref --short -q HEAD 2>/dev/null"))
        branch (fh:read "*l")]
    (fh:close)
    (when (and branch (~= branch "") (~= branch "HEAD"))
      branch)))

(fn branch-url [base-url branch]
  "Append the host-appropriate branch path to BASE-URL."
  (let [host (base-url:match "^https://([^/]+)")
        path (if (and host (host:match "bitbucket")) "/branch/" "/tree/")]
    (.. base-url path branch)))

;; Convert git remote url to github/bitbucket URL
;;
;; Supported types:
;;   - git@github.com:username/repo.git
;;   - git@github.com:username/repo
;;   - http://github.com/username/repo.git
;;   - http://github.com/username/repo
;;   - https://github.com/username/repo.git
;;   - https://github.com/username/repo
;;   - git://github.com/username/repo.git
;;   - git://github.com/username/repo
(fn mangle-url [url]
  "Return the mangled https url, or nil plus an error message."
  (let [stripped (url:gsub "%.git$" "")
        patterns ["^git@(.-):(.-)/(.-)$"
                  "^https?://(.-)/(.-)/(.-)$"
                  "^git://(.-)/(.-)/(.-)$"]
        m (accumulate [acc nil _ pat (ipairs patterns) :until acc]
            (let [m [(stripped:match pat)]]
              (when (> (length m) 0) m)))]
    (if m
        (create-url (. m 1) (. m 2) (. m 3))
        (values nil (.. "unsupported remote url: " url)))))

{:detect-remote detect-remote
 :mangle-url mangle-url
 :create-url create-url
 :current-branch current-branch
 :branch-url branch-url
 :shell-quote shell-quote}

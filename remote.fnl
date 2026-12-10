;; Port of remote.go: detect git remotes and mangle their urls.
;; Reads .git/config and .git/HEAD directly instead of shelling out to git.

(fn shell-quote [s]
  (.. "'" (s:gsub "'" "'\\''") "'"))

(fn trim [s]
  (s:match "^%s*(.-)%s*$"))

(fn read-file [path]
  (let [fh (io.open path "r")]
    (when fh
      (let [(ok content) (pcall fh.read fh "*a")]
        (fh:close)
        (and ok content)))))

(fn file-exists? [path]
  (let [fh (io.open path "r")]
    (if fh (do (fh:close) true) false)))

(fn join [dir sub]
  (if (sub:match "^/") sub (.. dir "/" sub)))

(fn git-dirs [dir]
  "Return (gitdir commondir) for the work tree at DIR, or nil.
   Handles bare repos and worktrees with a .git file."
  (let [dotgit (.. dir "/.git")
        gitdir (if (file-exists? (.. dotgit "/HEAD"))
                   dotgit
                   (if (file-exists? (.. dir "/HEAD")) ; bare repo
                       dir
                       (let [c (read-file dotgit)]      ; .git file (worktree)
                         (and c (case (c:match "gitdir:%s*(%S+)")
                                  gd (join dir gd))))))]
    (when gitdir
      (let [common (let [c (read-file (.. gitdir "/commondir"))]
                     (if c (join gitdir (trim c)) gitdir))]
        (values gitdir common)))))

(fn detect-remote [dir]
  "Return a list of remote tables {:name :url} parsed from .git/config,
   or nil plus an error message."
  (case (git-dirs dir)
    nil (values nil (.. "not a git repository: " dir))
    (_ common) (case (read-file (.. common "/config"))
                 nil (values nil (.. "cannot read " common "/config"))
                 content (let [remotes []]
                           (var remote nil)
                           (each [line (content:gmatch "[^\n]+")]
                             (let [l (trim line)]
                               (case (l:match "^%[remote \"(.-)\"%]")
                                 name (set remote name)
                                 nil (if (l:match "^%[")
                                         (set remote nil)
                                         (let [url (and remote
                                                        (or (l:match "^url%s*=%s*\"?(.-)\"?%s*$")
                                                            (l:match "^pushurl%s*=%s*\"?(.-)\"?%s*$")))]
                                           (when url
                                             (table.insert remotes
                                                           {:name remote :url url})))))))
                           remotes))))

(fn current-branch [dir]
  "Return the current branch name for the repo at DIR, or nil (detached)."
  (let [gitdir (git-dirs dir)]
    (when gitdir
      (let [head (read-file (.. gitdir "/HEAD"))]
        (and head (head:match "ref:%s*refs/heads/(.-)%s*$"))))))

(local host-aliases {"ssh.bitbucket.org" "bitbucket.org"})

(fn create-url [host user repo]
  (string.format "https://%s/%s/%s" (or (. host-aliases host) host) user repo))

(fn branch-url [base-url branch]
  "Append the host-appropriate branch path to BASE-URL."
  (.. base-url
      (if (base-url:match "bitbucket") "/branch/" "/tree/")
      branch))

;; Convert git remote url to github/bitbucket URL
;;
;; Supported types:
;;   - git@github.com:username/repo[.git]
;;   - http(s)://[user@]github.com/username/repo[.git]
;;   - git://github.com/username/repo[.git]
;;   - ssh://[git@]host/username/repo[.git]
(fn mangle-url [url]
  "Return the mangled https url, or nil plus an error message."
  (let [path (-> url
                 (string.gsub "%.git$" "")
                 (string.gsub "^%w+://" "")
                 (string.gsub "^[^@/]*@" "")
                 (string.gsub ":" "/"))]
    (case (path:match "^(.-)/(.-)/(.-)$")
      (host user repo) (create-url host user repo)
      _ (values nil (.. "unsupported remote url: " url)))))

{:detect-remote detect-remote
 :mangle-url mangle-url
 :create-url create-url
 :current-branch current-branch
 :branch-url branch-url
 :shell-quote shell-quote}

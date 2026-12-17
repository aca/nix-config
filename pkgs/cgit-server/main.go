// cgit-server serves the cgit web UI and git smart-HTTP protocol for
// git.internal, replacing fcgiwrap + Caddy FastCGI routing. TLS stays in
// Caddy, which reverse-proxies to this server.
package main

import (
	"flag"
	"fmt"
	"html"
	"io"
	"log"
	"net/http"
	"net/http/cgi"
	"os"
	"path/filepath"
	"regexp"
	"strings"
)

// Same matcher the Caddy config used: repo path followed by a git
// smart-HTTP protocol endpoint.
var gitPath = regexp.MustCompile(`^/([\w-/]+)(\.git)?/(info/refs|git-upload-pack|git-receive-pack|HEAD|objects/.+|refs/.+)$`)

func main() {
	listen := flag.String("listen", "127.0.0.1:8471", "listen address")
	cgitCGI := flag.String("cgit-cgi", "", "path to cgit.cgi")
	cgitStatic := flag.String("cgit-static", "", "directory with cgit.css/cgit.png")
	backend := flag.String("git-http-backend", "", "path to git-http-backend")
	projectRoot := flag.String("project-root", "", "GIT_PROJECT_ROOT for git-http-backend")
	flag.Parse()

	gitHandler := &cgi.Handler{
		Path: *backend,
		Env: []string{
			"GIT_HTTP_EXPORT_ALL=1",
			"GIT_PROJECT_ROOT=" + *projectRoot,
			"REMOTE_USER=anonymous",
		},
		// git reads ~/.gitconfig (includeIf for ~/src/git.internal)
		InheritEnv: []string{"HOME"},
	}
	cgitHandler := &cgi.Handler{
		Path:       *cgitCGI,
		Env:        []string{"CGIT_CONFIG=/etc/cgitrc"},
		InheritEnv: []string{"HOME"},
	}
	static := http.StripPrefix("/cgit-css/", http.FileServer(http.Dir(*cgitStatic)))
	gitPrefixed := http.StripPrefix("/git", gitHandler)

	http.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		switch {
		case strings.HasPrefix(r.URL.Path, "/cgit-css/"):
			static.ServeHTTP(w, r)
		case strings.HasPrefix(r.URL.Path, "/git/"):
			gitPrefixed.ServeHTTP(w, r)
		case gitPath.MatchString(r.URL.Path):
			gitHandler.ServeHTTP(w, r)
		case strings.HasPrefix(r.URL.Path, "/upload"):
			handleUpload(w, r)
		default:
			cgitHandler.ServeHTTP(w, r)
		}
	})

	log.Printf("listening on %s", *listen)
	log.Fatal(http.ListenAndServe(*listen, nil))
}

const uploadForm = `<html>
<body>
<h2>Upload File to Repository</h2>
<form method="post" enctype="multipart/form-data">
    Repository: <input type="text" name="repo" required><br><br>
    File: <input type="file" name="file" required><br><br>
    <input type="submit" value="Upload">
</form>
</body>
</html>`

// Saves an uploaded file to /tmp for a repository under
// /var/lib/git/repositories (same behavior as the old upload-handler.py CGI).
func handleUpload(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		io.WriteString(w, uploadForm)
		return
	}
	file, hdr, err := r.FormFile("file")
	if err != nil {
		http.Error(w, "no file selected", http.StatusBadRequest)
		return
	}
	defer file.Close()

	repo := filepath.Base(r.FormValue("repo"))
	if _, err := os.Stat("/var/lib/git/repositories/" + repo + ".git"); err != nil {
		http.Error(w, "repository not found", http.StatusNotFound)
		return
	}

	name := filepath.Base(hdr.Filename)
	dst, err := os.Create("/tmp/git-upload-" + name)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	defer dst.Close()
	if _, err := io.Copy(dst, file); err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}

	fmt.Fprintf(w, `<html><body>
<h2>File uploaded successfully</h2>
<p>File: %s</p>
<p>Repository: %s</p>
<p><a href='/'>Back to repositories</a></p>
</body></html>`, html.EscapeString(name), html.EscapeString(repo))
}

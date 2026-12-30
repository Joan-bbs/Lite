package admin

import (
	"strings"

	"github.com/Joan-bbs/lite/pkg/config"
	"github.com/Joan-bbs/lite/pkg/themehttp"
)

func loadGitHubProxy() string {
	value, err := config.GetAs[string](config.GitHubProxyKey)
	if err != nil {
		return ""
	}
	return strings.TrimSpace(value)
}

func applyThemeGitHubProxy(rawURL string) string {
	return themehttp.RewriteGitHubURL(rawURL, loadGitHubProxy())
}

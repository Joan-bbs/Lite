package oauth

import (
	_ "github.com/Joan-bbs/lite/web/oauth/factory"
	_ "github.com/Joan-bbs/lite/web/oauth/generic"
	_ "github.com/Joan-bbs/lite/web/oauth/github"
	_ "github.com/Joan-bbs/lite/web/oauth/qq"
)

//empty function to ensure all OIDC providers are registered

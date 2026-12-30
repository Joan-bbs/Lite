package client

import (
	"github.com/Joan-bbs/lite/database/clients"
	v2 "github.com/Joan-bbs/lite/protocol/v2"
)

func getClientRuntimeConfig(uuid string) (*v2.ConfigParams, error) {
	return clients.RuntimeConfigForAgent(uuid)
}

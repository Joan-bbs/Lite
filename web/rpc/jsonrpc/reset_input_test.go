package jsonrpc

import (
	"errors"
	"fmt"
	"net/http"
	"testing"

	"github.com/Joan-bbs/lite/database/clients"
)

func TestResetInputStatus(t *testing.T) {
	bad := fmt.Errorf("%w: bad time", clients.ErrInvalidResetSchedule)
	if rpcErrorHTTPStatus(clientEditError(bad).Code) != http.StatusBadRequest {
		t.Fatal("invalid schedule should return 400")
	}
	if rpcErrorHTTPStatus(clientEditError(errors.New("storage failure")).Code) != http.StatusInternalServerError {
		t.Fatal("storage error should remain 500")
	}
}

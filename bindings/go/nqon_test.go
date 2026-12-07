// SPDX-License-Identifier: Apache-2.0
package nqon

import "testing"

func TestProjectLatest(t *testing.T) {
	doc, err := LoadFile("../../examples/project-latest.nqon")
	if err != nil {
		t.Fatal(err)
	}
	if doc["name"] != "demo" || doc["version"] != ">" || doc["private"] != true {
		t.Fatalf("unexpected doc: %#v", doc)
	}
	pkgs := doc["packages"].(map[string]any)
	if pkgs["forge"] != ">" {
		t.Fatalf("unexpected forge: %#v", pkgs["forge"])
	}
	if err := Validate("a=1 a=2"); err == nil {
		t.Fatal("expected duplicate key error")
	}
}

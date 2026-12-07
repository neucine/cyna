package svd

import (
	"bytes"
	"strings"
	"testing"
)

func TestSafeFieldNameEscapesProtocol(t *testing.T) {
	if got := safeFieldName("protocol"); got != "`protocol`" {
		t.Fatalf("expected escaped Cyna keyword, got %q", got)
	}
}

func TestPeripheralFilterRetainsRequestedDefinitions(t *testing.T) {
	var out bytes.Buffer
	if err := Convert(strings.NewReader(testSVD), &out, Options{Peripherals: []string{"GPIO1"}}); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(out.String(), "pub struct gpio1") || strings.Contains(out.String(), "pub struct gpio0") {
		t.Fatalf("filter emitted wrong peripherals: %s", out.String())
	}
	if err := Convert(strings.NewReader(testSVD), &out, Options{Peripherals: []string{"MISSING"}}); err == nil {
		t.Fatal("unknown peripheral should fail")
	}
}

func TestGeneratedOutputHasNoTrailingWhitespace(t *testing.T) {
	var out bytes.Buffer
	if err := Convert(strings.NewReader(testSVD), &out, Options{}); err != nil {
		t.Fatal(err)
	}
	for lineNumber, line := range strings.Split(out.String(), "\n") {
		if strings.TrimRight(line, " \t") != line {
			t.Fatalf("line %d has trailing whitespace: %q", lineNumber+1, line)
		}
	}
}

func TestUppercaseHexAddress(t *testing.T) {
	if got := toNumber("0X50021000"); got != 0x50021000 {
		t.Fatalf("uppercase hex address parsed as %#x", got)
	}
}

func TestEffectiveRegisterAccessFromFields(t *testing.T) {
	for _, test := range []struct {
		name string
		reg  Register
		want string
	}{
		{"uniform write-only", Register{Fields: []Field{{Access: "write-only"}, {Access: "write-only"}}}, "write-only"},
		{"uniform read-only", Register{Fields: []Field{{Access: "read-only"}}}, "read-only"},
		{"mixed fields", Register{Fields: []Field{{Access: "read-only"}, {Access: "write-only"}}}, "read-write"},
		{"unspecified field", Register{Fields: []Field{{Access: "write-only"}, {}}}, "read-write"},
		{"register override", Register{Access: "read-only", Fields: []Field{{Access: "write-only"}}}, "read-only"},
	} {
		t.Run(test.name, func(t *testing.T) {
			if got := effectiveRegisterAccess(test.reg, "read-write"); got != test.want {
				t.Fatalf("got %q, want %q", got, test.want)
			}
		})
	}
}

func TestEffectiveModifiedWriteValues(t *testing.T) {
	uniform := Register{Fields: []Field{{ModifiedWriteValues: "oneToClear"}, {ModifiedWriteValues: "oneToClear"}}}
	if got := effectiveModifiedWriteValues(uniform); got != "oneToClear" {
		t.Fatalf("uniform fields: got %q", got)
	}
	uniform.Fields[1].ModifiedWriteValues = "oneToSet"
	if got := effectiveModifiedWriteValues(uniform); got != "" {
		t.Fatalf("mixed fields: got %q", got)
	}
	uniform.ModifiedWriteValues = "oneToClear"
	if got := effectiveModifiedWriteValues(uniform); got != "oneToClear" {
		t.Fatalf("register override: got %q", got)
	}
}

func TestGenerateWriteOneToClearRegister(t *testing.T) {
	input := strings.Replace(testSVD, "<name>OUTEN</name>", "<name>OUTEN</name><modifiedWriteValues>oneToClear</modifiedWriteValues>", 1)
	var out bytes.Buffer
	if err := Convert(strings.NewReader(input), &out, Options{}); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(out.String(), "pub const outen: mmio.Reg32W1C<gpio0.Outen>") {
		t.Fatal("oneToClear register did not use W1C wrapper")
	}
}

func TestGenerateCynaHandlesDerivesArraysClustersAccessAndEnums(t *testing.T) {
	var out bytes.Buffer
	if err := Convert(strings.NewReader(testSVD), &out, Options{}); err != nil {
		t.Fatal(err)
	}
	text := out.String()
	for _, needle := range []string{
		"pub const vendor: string = \"Acme\";",
		"pub const width: u32 = 32;",
		"pub struct gpio0",
		"pub enum Bits: u4",
		"reserved_0 = 0,",
		"pin0 = 1,",
		"reserved_3 = 3,",
		"pub packed struct Outen",
		"pub bits: gpio0.Outen.Bits;",
		"/// SVD writeConstraint: range 0..255",
		"/// SVD resetValue: 0x0",
		"pub const outen: mmio.Reg32<gpio0.Outen> = { addr: 0x1000 };",
		"/// SVD access: read-only",
		"pub const input: mmio.Reg32RO<gpio0.Input> = { addr: 0x1004 };",
		"pub packed struct Out",
		"/// SVD readAction: clear",
		"pub raw: u32;",
		"pub const out0: mmio.Reg32<gpio0.Out> = { addr: 0x1010 };",
		"pub const out: [2]mmio.Reg32<gpio0.Out> = [2]mmio.Reg32<gpio0.Out> [",
		"gpio0.out0,",
		"gpio0.out1,",
		"pub const bank_cfg: mmio.Reg32<gpio0.BankCfg> = { addr: 0x1020 };",
		"res0: u4;",
		"pub struct gpio1",
	} {
		if !strings.Contains(text, needle) {
			t.Fatalf("generated output missing %q\n%s", needle, text)
		}
	}
}

func TestParseEnumValueAllowsHexAndRejectsWildcards(t *testing.T) {
	if value, ok := parseEnumValue("0x4"); !ok || value != 4 {
		t.Fatalf("expected 0x4 to parse as 4, got value=%d ok=%v", value, ok)
	}
	if value, ok := parseEnumValue("1 << 3"); !ok || value != 8 {
		t.Fatalf("expected shift expression to parse as 8, got value=%d ok=%v", value, ok)
	}
	if _, ok := parseEnumValue("#1x0"); ok {
		t.Fatal("expected wildcard enum value to be rejected")
	}
}

func TestGenerateCynaDropsOverlappingFields(t *testing.T) {
	var out bytes.Buffer
	if err := Convert(strings.NewReader(overlapSVD), &out, Options{}); err != nil {
		t.Fatal(err)
	}
	text := out.String()
	for _, needle := range []string{
		"pub res0: u1;",
		"pub b: u2;",
		"pub c: u1;",
	} {
		if !strings.Contains(text, needle) {
			t.Fatalf("generated output missing %q\n%s", needle, text)
		}
	}
	for _, needle := range []string{
		"pub a0:",
		"pub a1:",
	} {
		if strings.Contains(text, needle) {
			t.Fatalf("generated output should drop overlapping field %q\n%s", needle, text)
		}
	}
}

const testSVD = `
<device>
  <vendor>Acme</vendor>
  <name>DemoSoc</name>
  <width>32</width>
  <peripherals>
    <peripheral>
      <name>GPIO0</name>
      <baseAddress>0x1000</baseAddress>
      <registers>
        <register>
          <name>OUTEN</name>
          <addressOffset>0x0</addressOffset>
          <size>32</size>
          <resetValue>0x0</resetValue>
          <writeConstraint>
            <range>
              <minimum>0</minimum>
              <maximum>255</maximum>
            </range>
          </writeConstraint>
          <fields>
            <field>
              <name>BITS</name>
              <bitOffset>0</bitOffset>
              <bitWidth>4</bitWidth>
              <enumeratedValues>
                <enumeratedValue><name>PIN0</name><value>1</value></enumeratedValue>
                <enumeratedValue><name>PIN1</name><value>2</value></enumeratedValue>
                <enumeratedValue><name>PIN2</name><value>4</value></enumeratedValue>
              </enumeratedValues>
            </field>
            <field derivedFrom="BITS">
              <name>OTHER</name>
              <bitOffset>8</bitOffset>
            </field>
          </fields>
        </register>
        <register derivedFrom="OUTEN">
          <name>INPUT</name>
          <addressOffset>0x4</addressOffset>
          <access>read-only</access>
        </register>
        <register>
          <dim>2</dim>
          <dimIncrement>4</dimIncrement>
          <name>OUT%s</name>
          <addressOffset>0x10</addressOffset>
          <size>32</size>
          <fields>
            <field><name>RAW</name><bitOffset>0</bitOffset><bitWidth>32</bitWidth><readAction>clear</readAction></field>
          </fields>
        </register>
        <cluster>
          <dim>1</dim>
          <name>BANK%s</name>
          <addressOffset>0x20</addressOffset>
          <register>
            <name>CFG</name>
            <addressOffset>0x0</addressOffset>
            <fields>
              <field><name>ENABLE</name><lsb>0</lsb><msb>0</msb></field>
            </fields>
          </register>
        </cluster>
      </registers>
    </peripheral>
    <peripheral derivedFrom="GPIO0">
      <name>GPIO1</name>
      <baseAddress>0x2000</baseAddress>
    </peripheral>
  </peripherals>
</device>`

const overlapSVD = `
<device>
  <vendor>Acme</vendor>
  <name>OverlapSoc</name>
  <width>32</width>
  <peripherals>
    <peripheral>
      <name>REGS</name>
      <baseAddress>0x1000</baseAddress>
      <registers>
        <register>
          <name>BAD</name>
          <addressOffset>0x0</addressOffset>
          <size>4</size>
          <fields>
            <field><name>A0</name><lsb>0</lsb><msb>0</msb></field>
            <field><name>A1</name><lsb>0</lsb><msb>0</msb></field>
            <field><name>B</name><lsb>1</lsb><msb>2</msb></field>
            <field><name>C</name><lsb>3</lsb><msb>3</msb></field>
          </fields>
        </register>
      </registers>
    </peripheral>
  </peripherals>
</device>`

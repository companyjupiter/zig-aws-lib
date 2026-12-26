// Forwards bytes to the benchmark server, with or without TLS on the side of the client.
// proxy plain|tls PORT [CA_FILE]   Prints its own port. With tls, adds its certificate to CA_FILE.
package main

import (
	"crypto/rand"
	"crypto/rsa"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/pem"
	"fmt"
	"io"
	"log"
	"math/big"
	"net"
	"os"
	"time"
)

// These hide ReadFrom and WriteTo. Plain connections would otherwise be copied inside the
// kernel, and the two modes would differ by more than TLS.
type reader struct{ io.Reader }
type writer struct{ io.Writer }

func main() {
	listener, err := net.Listen("tcp4", "127.0.0.1:0")
	check(err)
	port := listener.Addr().(*net.TCPAddr).Port
	if os.Args[1] == "tls" {
		listener = tls.NewListener(listener, &tls.Config{Certificates: []tls.Certificate{certificate(port, os.Args[3])}})
	}
	fmt.Println(port)
	for {
		client, err := listener.Accept()
		check(err)
		go forward(client, "127.0.0.1:"+os.Args[2])
	}
}

func forward(client net.Conn, address string) {
	defer client.Close()
	server, err := net.Dial("tcp4", address)
	check(err)
	defer server.Close()
	go func() {
		io.CopyBuffer(writer{server}, reader{client}, make([]byte, 64*1024))
		server.(*net.TCPConn).CloseWrite()
	}()
	io.CopyBuffer(writer{client}, reader{server}, make([]byte, 64*1024))
}

// certificate makes a self-signed RSA certificate for localhost. Its name is unique, because
// clients look up the issuer by name.
func certificate(port int, file string) tls.Certificate {
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	check(err)
	template := &x509.Certificate{
		SerialNumber: big.NewInt(1), Subject: pkix.Name{CommonName: fmt.Sprintf("benchmark-%d", port)}, DNSNames: []string{"localhost"},
		NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().Add(24 * time.Hour),
		KeyUsage: x509.KeyUsageDigitalSignature | x509.KeyUsageCertSign, IsCA: true, BasicConstraintsValid: true,
	}
	der, err := x509.CreateCertificate(rand.Reader, template, template, &key.PublicKey, key)
	check(err)
	out, err := os.OpenFile(file, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o644)
	check(err)
	check(pem.Encode(out, &pem.Block{Type: "CERTIFICATE", Bytes: der}))
	check(out.Close())
	return tls.Certificate{Certificate: [][]byte{der}, PrivateKey: key}
}

func check(err error) {
	if err != nil {
		log.Fatal(err)
	}
}

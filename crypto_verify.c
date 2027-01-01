#include <secp256k1.h>
#include <secp256k1_schnorrsig.h>

#include <stdio.h>
#include <string.h>

static int hex_value(char digit) {
  if ('0' <= digit && digit <= '9') {
    return digit - '0';
  }
  if ('a' <= digit && digit <= 'f') {
    return digit - 'a' + 10;
  }
  if ('A' <= digit && digit <= 'F') {
    return digit - 'A' + 10;
  }
  return -1;
}

static int decode_hex(const char *text, unsigned char *output, size_t size) {
  if (strlen(text) != size * 2) {
    return 0;
  }

  for (size_t i = 0; i < size; ++i) {
    int high = hex_value(text[i * 2]);
    int low = hex_value(text[(i * 2) + 1]);
    if (high < 0 || low < 0) {
      return 0;
    }
    output[i] = (unsigned char)((high << 4) | low);
  }
  return 1;
}

int main(int argc, char **argv) {
  unsigned char signature[64];
  unsigned char message[32];
  secp256k1_xonly_pubkey public_key;
  int valid = 0;

  if (argc == 4 &&
      decode_hex(argv[1], message, sizeof(message)) &&
      decode_hex(argv[2], signature, sizeof(signature))) {
    unsigned char key_bytes[32];
    if (decode_hex(argv[3], key_bytes, sizeof(key_bytes))) {
      secp256k1_context *context =
          secp256k1_context_create(SECP256K1_CONTEXT_VERIFY);
      if (context != NULL &&
          secp256k1_xonly_pubkey_parse(context, &public_key, key_bytes)) {
        valid = secp256k1_schnorrsig_verify(
            context, signature, message, sizeof(message), &public_key);
      }
      if (context != NULL) {
        secp256k1_context_destroy(context);
      }
    }
  }

  fputs(valid ? "true" : "false", stdout);
  return 0;
}

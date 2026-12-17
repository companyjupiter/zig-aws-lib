const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.emr.createSecurityConfiguration(client, a, "zig-demo", "{\"EncryptionConfiguration\":{\"EnableInTransitEncryption\":true,\"InTransitEncryptionConfiguration\":{\"TLSCertificateConfiguration\":{\"CertificateProviderType\":\"PEM\",\"S3Object\":\"s3://examplebucket/certs.zip\"}}}}");
    std.debug.print("Name: {s}\n", .{result.Name});
}

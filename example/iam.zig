const aws = @import("aws");

pub fn run(creds: aws.Credentials, date: []const u8) !void {
    const login: aws.iam.Login = .{ .region = "us-east-1", .user = "demo", .date = date, .credentials = creds };
    // Pass each token to its driver before reusing the buffer.
    var buf: [4096]u8 = undefined;
    _ = try aws.iam.rds(&buf, "demo.abc.us-east-1.rds.amazonaws.com", 5432, login);
    _ = try aws.iam.elastiCache(&buf, "demo-cache", login);
    _ = try aws.iam.elastiCacheServerless(&buf, "demo-serverless", login);
}

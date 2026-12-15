import {
  DeleteObjectCommand,
  GetObjectCommand,
  HeadBucketCommand,
  ListObjectsV2Command,
  PutObjectCommand,
  S3Client,
} from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";
import { getOptionalEnv } from "@/lib/utils/env";

const DEFAULT_BUCKET = "uploads";

let cachedS3Client: S3Client | null = null;

function getS3Client(): S3Client {
  if (!cachedS3Client) {
    const endpoint = getOptionalEnv("AWS_ENDPOINT_URL_S3");
    const region = getOptionalEnv("AWS_REGION", "us-east-2");
    cachedS3Client = new S3Client({
      region,
      ...(endpoint ? { endpoint } : {}),
      // Neon Object Storage requires path-style addressing and SigV4.
      forcePathStyle: true,
    });
  }
  return cachedS3Client;
}

export async function putTranscriptExport(options: {
  userId: string;
  jobId: string;
  content: string;
}): Promise<{ bucket: string; key: string }> {
  const s3 = getS3Client();
  const key = `exports/${options.userId}/${options.jobId}.txt`;

  await s3.send(
    new PutObjectCommand({
      Bucket: DEFAULT_BUCKET,
      Key: key,
      Body: options.content,
      ContentType: "text/plain; charset=utf-8",
    }),
  );

  return { bucket: DEFAULT_BUCKET, key };
}

export async function getTranscriptExportSignedUrl(
  key: string,
  expiresInSeconds = 3600,
): Promise<string> {
  const s3 = getS3Client();
  return getSignedUrl(
    s3,
    new GetObjectCommand({ Bucket: DEFAULT_BUCKET, Key: key }),
    { expiresIn: expiresInSeconds },
  );
}

export async function readStorageObjectText(key: string): Promise<string> {
  const s3 = getS3Client();
  const res = await s3.send(
    new GetObjectCommand({ Bucket: DEFAULT_BUCKET, Key: key }),
  );
  return (await res.Body?.transformToString("utf-8")) ?? "";
}

export async function deleteStorageObject(key: string): Promise<void> {
  const s3 = getS3Client();
  await s3.send(
    new DeleteObjectCommand({ Bucket: DEFAULT_BUCKET, Key: key }),
  );
}

export async function checkStorageBucketHealth(): Promise<{
  connected: boolean;
  bucket: string;
  objectCount: number;
}> {
  const s3 = getS3Client();
  await s3.send(new HeadBucketCommand({ Bucket: DEFAULT_BUCKET }));
  const listed = await s3.send(
    new ListObjectsV2Command({ Bucket: DEFAULT_BUCKET, MaxKeys: 10 }),
  );
  return {
    connected: true,
    bucket: DEFAULT_BUCKET,
    objectCount: listed.KeyCount ?? 0,
  };
}

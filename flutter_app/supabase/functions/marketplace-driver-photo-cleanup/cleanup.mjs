// Scheduled backend cleanup. The request cannot choose a project, path, or bucket.
export async function runDriverPhotoCleanup({ url, serviceKey, fetchImpl = fetch }) {
  const endpoint = url.replace(/\/$/, '');
  const headers = {
    apikey: serviceKey,
    Authorization: `Bearer ${serviceKey}`,
    'Content-Type': 'application/json',
  };
  const rpc = async (reconcileOnly) => {
    const response = await fetchImpl(
      endpoint + '/rest/v1/rpc/claim_marketplace_driver_photo_cleanup_service',
      { method: 'POST', headers, body: JSON.stringify({ reconcile_only: reconcileOnly }) },
    );
    if (!response.ok) throw new Error('CLEANUP_CLAIM_FAILED');
    const result = await response.json();
    if (!result || !Array.isArray(result.paths) || result.paths.length > 50 ||
        !result.paths.every((path) => typeof path === 'string' &&
          /^[0-9a-f-]{36}\/[0-9a-f-]{36}\.(jpg|png|webp)$/.test(path))) {
      throw new Error('CLEANUP_INVALID_RESPONSE');
    }
    return result;
  };
  const claim = await rpc(false);
  if (!claim.paths.length) {
    return { ok: true, seeded: claim.seeded, requested: 0, reconciled: claim.reconciled };
  }
  // Storage owns physical deletion. An RPC after the request verifies absence
  // rather than relying on Storage's success count. Retired assets remain
  // queued if the operation fails or only some files were removed.
  let storageOk = false;
  try {
    const removed = await fetchImpl(endpoint + '/storage/v1/object/marketplace-media', {
      method: 'DELETE', headers, body: JSON.stringify({ prefixes: claim.paths }),
    });
    storageOk = removed.ok;
  } catch {
    // Reconcile partial successes; remaining files are retried next day.
  }
  const confirmed = await rpc(true);
  const reconciled = Number(confirmed.reconciled || 0);
  const verified = new Set(Array.isArray(confirmed.reconciled_paths) ? confirmed.reconciled_paths : []);
  return {
    ok: storageOk && claim.paths.every((path) => verified.has(path)),
    seeded: claim.seeded,
    requested: claim.paths.length,
    reconciled: Number(claim.reconciled || 0) + reconciled,
  };
}

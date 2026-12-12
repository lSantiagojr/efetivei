enum ProfileLinkDecision {
  rejectInvalidId,

  keepGuestSeparate,

  requireConsent,

  linkLocalData,

  alreadyLinked,

  isolateOtherAccount,
}

/// O consentimento vale apenas para a conta que o recebeu.
ProfileLinkDecision decideProfileLink({
  required String? accountId,
  required String? localOwnerId,
  String? consentedAccountId,
}) {
  final ids = [accountId, localOwnerId, consentedAccountId];
  if (ids.any((id) => id != null && id.trim().isEmpty)) {
    return ProfileLinkDecision.rejectInvalidId;
  }
  if (accountId == null) return ProfileLinkDecision.keepGuestSeparate;
  if (localOwnerId == accountId) return ProfileLinkDecision.alreadyLinked;
  if (localOwnerId != null) return ProfileLinkDecision.isolateOtherAccount;
  return consentedAccountId == accountId
      ? ProfileLinkDecision.linkLocalData
      : ProfileLinkDecision.requireConsent;
}

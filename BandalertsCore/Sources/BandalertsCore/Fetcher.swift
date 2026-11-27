import Foundation

/// One refresh of one account: today's net volume and MRR, recorded independently so
/// a failure in one never blanks the other.
public enum AccountFetcher {
    public static func refresh(_ reading: AccountReading, client: StripeClient, now: Date,
                               timeZone: TimeZone = DayWindow.losAngeles) async -> AccountReading {
        var updated = reading
        let window = DayWindow.containing(now, in: timeZone)

        async let netResult: Result<NetSnapshot, Error> = {
            do {
                async let txns = client.balanceTransactions(in: window)
                async let balance = client.balance()
                let (t, b) = try await (txns, balance)
                return .success(NetSnapshot(byCurrency: NetVolume.compute(t, window: window),
                                            settlementCurrencies: b.currencies,
                                            window: window, fetchedAt: now))
            } catch { return .failure(error) }
        }()
        async let mrrResult: Result<MRRSnapshot, Error> = {
            do {
                let subs = try await client.activeSubscriptions()
                return .success(MRRSnapshot(result: MRR.compute(subs), fetchedAt: now))
            } catch { return .failure(error) }
        }()

        switch await netResult {
        case .success(let snap): updated.net.recordSuccess(snap)
        case .failure(let error) where isCancellation(error): break   // leave state as it was
        case .failure(let error): updated.net.recordFailure(error.localizedDescription)
        }
        switch await mrrResult {
        case .success(let snap): updated.mrr.recordSuccess(snap)
        case .failure(let error) where isCancellation(error): break
        case .failure(let error): updated.mrr.recordFailure(error.localizedDescription)
        }
        return updated
    }

    public static func isCancellation(_ error: Error) -> Bool {
        if case StripeError.cancelled = error { return true }
        return error is CancellationError
    }
}

import { useEffect, useState } from 'react';
import { PawPrint, Users } from 'lucide-react';
import { Link } from 'react-router-dom';
import { doctorPetService, type VeterinaryPetOwner } from '@/services/doctorPetService';

export function VeterinaryPetOwnersPage() {
  const [page, setPage] = useState(1);
  const [revision, setRevision] = useState(0);
  const [owners, setOwners] = useState<VeterinaryPetOwner[]>([]);
  const [hasMore, setHasMore] = useState(false);
  const [loading, setLoading] = useState(true);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let current = true;
    setLoading(true);
    setFailed(false);
    doctorPetService.getVeterinaryPetOwners(page).then(
      (result) => {
        if (!current) return;
        setOwners(result.items);
        setHasMore(result.hasMore);
        setLoading(false);
      },
      () => {
        if (!current) return;
        setOwners([]);
        setHasMore(false);
        setFailed(true);
        setLoading(false);
      },
    );
    return () => { current = false; };
  }, [page, revision]);

  return (
    <section className="space-y-4 pb-8">
      <h1 className="flex items-center gap-2 text-2xl font-bold text-[#191c1d]">
        <Users className="size-6 shrink-0 text-[#3f1d8b]" aria-hidden="true" />
        Pet Owners
      </h1>
      {loading ? <p role="status">Loading pet owners…</p> : failed ? (
        <div role="alert" className="rounded-xl border border-red-200 bg-red-50 p-4 text-red-800">
          Could not load pet owners.{' '}
          <button type="button" className="font-semibold underline" onClick={() => setRevision((value) => value + 1)}>Retry</button>
        </div>
      ) : owners.length === 0 ? (
        <p className="rounded-xl border border-[#e1e3e4] bg-white p-5">No pet owners on this page.</p>
      ) : (
        <ul className="grid gap-4 sm:grid-cols-2">
          {owners.map((owner) => (
            <li key={owner.id} className="min-w-0 space-y-4 rounded-xl border border-[#e1e3e4] bg-white p-4 shadow-sm [overflow-wrap:anywhere]">
              <h2 className="font-semibold text-[#191c1d]">{owner.name || 'Guardian name unavailable'}</h2>
              <dl className="space-y-2 text-sm text-[#494552]">
                <div><dt className="font-semibold">Phone</dt><dd>{owner.phone || 'Unavailable'}</dd></div>
                <div><dt className="font-semibold">Email</dt><dd>{owner.email || 'Unavailable'}</dd></div>
              </dl>
              <div className="border-t border-[#e1e3e4] pt-3">
                <h3 className="text-sm font-semibold text-[#191c1d]">Animals in your care</h3>
                <ul className="mt-2 space-y-1">
                  {owner.animals.map((animal) => (
                    <li key={animal.id}>
                      <Link
                        to={`/veterinary/pets?petId=${encodeURIComponent(animal.id)}&tab=encounters`}
                        className="flex min-h-10 items-center gap-2 rounded-lg px-2 text-sm text-[#3f1d8b] hover:bg-purple-50 focus-visible:outline focus-visible:outline-2"
                      >
                        <PawPrint className="size-4 shrink-0" aria-hidden="true" />
                        <span className="min-w-0"><strong>{animal.name}</strong> · {animal.species}</span>
                      </Link>
                    </li>
                  ))}
                </ul>
              </div>
            </li>
          ))}
        </ul>
      )}
      {(page > 1 || hasMore) && (
        <div className="flex flex-wrap items-center gap-3 text-sm">
          <button type="button" disabled={loading || page === 1} className="rounded-lg border border-purple-200 px-3 py-2 text-[#3f1d8b] disabled:opacity-50" onClick={() => setPage((value) => value - 1)}>Previous</button>
          <span>Page {page}</span>
          <button type="button" disabled={loading || !hasMore} className="rounded-lg border border-purple-200 px-3 py-2 text-[#3f1d8b] disabled:opacity-50" onClick={() => setPage((value) => value + 1)}>Next</button>
        </div>
      )}
    </section>
  );
}


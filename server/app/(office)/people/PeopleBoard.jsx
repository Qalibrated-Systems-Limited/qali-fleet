"use client";

import { useActionState, useState } from "react";
import { addPerson, resetPassword, savePerson } from "@/app/actions/people";
import { Alert, Badge, Btn, Card, DataTable, Input, Modal, SectionHeader, Select } from "@/components/erp-ui";

const when = (iso) =>
  iso ? new Date(iso).toLocaleString("en-KE", { day: "2-digit", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" }) : "Never";

/** A one-time password: shown once, never stored in the clear. */
function PasswordBox({ password }) {
  return (
    <div style={{ border: "2px dashed var(--erp-amber)", borderRadius: 10, padding: 16, textAlign: "center", marginBottom: 14 }}>
      <div style={{ fontSize: 12, color: "var(--muted-foreground)" }}>One-time password</div>
      <div style={{ fontSize: 24, fontWeight: 800, letterSpacing: 2, fontFamily: "monospace", margin: "8px 0" }}>{password}</div>
      <div style={{ fontSize: 12, color: "var(--muted-foreground)" }}>Give it to them in person. It is not shown again.</div>
    </div>
  );
}

function Done({ state, onClose }) {
  return (
    <>
      <Alert type="success">{state.message}</Alert>
      {state.password && <PasswordBox password={state.password} />}
      <div style={{ textAlign: "right" }}><Btn onClick={onClose}>Done</Btn></div>
    </>
  );
}

function AddPerson({ roles, onClose }) {
  const [state, action, pending] = useActionState(addPerson, {});
  return (
    <Modal title="Add an office person" onClose={onClose} width={500}>
      {state?.success ? (
        <Done state={state} onClose={onClose} />
      ) : (
        <form action={action}>
          {state?.error && <Alert type="error">{state.error}</Alert>}
          <Input name="name" label="Full name" required />
          <Input name="email" label="Email (they sign in with it)" type="email" required autoComplete="off" />
          <Select
            name="role"
            label="Role"
            required
            defaultValue="Fleet Manager"
            options={roles.filter((r) => r.name !== "Driver").map((r) => ({ value: r.name, label: `${r.name}: ${r.note}` }))}
          />
          <Input name="phone" label="Phone number" placeholder="+254 7…" />
          <p style={{ fontSize: 12, color: "var(--muted-foreground)", margin: "0 0 14px" }}>
            Drivers are registered on Fleet setup → Drivers, which also puts them on the phones.
          </p>
          <div style={{ textAlign: "right" }}><Btn type="submit" disabled={pending}>Add and get a password</Btn></div>
        </form>
      )}
    </Modal>
  );
}

function EditPerson({ person, roles, onClose }) {
  const [state, action, pending] = useActionState(savePerson, {});
  return (
    <Modal title={`Change ${person.name}`} onClose={onClose} width={500}>
      {state?.success ? (
        <Done state={state} onClose={onClose} />
      ) : (
        <form action={action}>
          {state?.error && <Alert type="error">{state.error}</Alert>}
          <input type="hidden" name="id" value={person.id} />
          <Input name="name" label="Full name" defaultValue={person.name} required readOnly={person.role === "Driver"}
            note={person.role === "Driver" ? "The phones know drivers by name; it is kept as it is." : undefined} />
          <Select name="role" label="Role" defaultValue={person.role} options={roles.map((r) => ({ value: r.name, label: `${r.name}: ${r.note}` }))} />
          <Input name="phone" label="Phone number" defaultValue={person.phone} />
          <Select
            name="status"
            label="Status"
            defaultValue={person.status}
            options={[
              { value: "active", label: "Active" },
              { value: "inactive", label: "Inactive: cannot sign in anywhere" },
            ]}
          />
          <p style={{ fontSize: 12, color: "var(--muted-foreground)", margin: "0 0 14px" }}>
            Changing the role or making them inactive signs them out everywhere, on the web and on phones.
          </p>
          <div style={{ textAlign: "right" }}><Btn type="submit" disabled={pending}>Save</Btn></div>
        </form>
      )}
    </Modal>
  );
}

function ResetPassword({ person, onClose }) {
  const [state, action, pending] = useActionState(resetPassword, {});
  return (
    <Modal title={`New password for ${person.name}`} onClose={onClose} width={480}>
      {state?.success ? (
        <Done state={state} onClose={onClose} />
      ) : (
        <form action={action}>
          {state?.error && <Alert type="error">{state.error}</Alert>}
          <input type="hidden" name="id" value={person.id} />
          {!person.email && (
            <Input name="email" label="Email they will sign in with" type="email" required autoComplete="off"
              note="They have none yet: drivers sign in with a PIN only." />
          )}
          <p style={{ fontSize: 13, margin: "0 0 14px" }}>
            They get a one-time password and choose their own at the next sign-in. Their current sign-ins end.
          </p>
          <div style={{ textAlign: "right" }}><Btn type="submit" variant="danger" disabled={pending}>Give a new password</Btn></div>
        </form>
      )}
    </Modal>
  );
}

export default function PeopleBoard({ me, company, roles, people }) {
  const [modal, setModal] = useState(null);
  const active = people.filter((p) => p.status === "active").length;
  return (
    <Card>
      <SectionHeader
        title="People"
        sub={`Who signs in to QaliFleet. ${active} active${company?.maxUsers ? ` of ${company.maxUsers} allowed` : ""}.`}
        action={<Btn onClick={() => setModal({ kind: "add" })}>+ Add an office person</Btn>}
      />
      <DataTable
        headers={["Name", "Role", "Signs in with", "Status", "Last sign-in", ""]}
        rows={people.map((p) => [
          <div key="n">
            <div style={{ fontWeight: 600 }}>{p.name}{p.id === me ? " (you)" : ""}</div>
            <div style={{ fontSize: 12, color: "var(--muted-foreground)" }}>{p.email || p.phone || "—"}</div>
          </div>,
          p.role,
          p.role === "Driver" && !p.hasPassword ? "PIN on a company phone" : p.mustChangePassword ? "One-time password" : "Email and password",
          p.status === "active" ? <Badge key="s" variant="green">Active</Badge> : <Badge key="s">Inactive</Badge>,
          when(p.lastSignInAt),
          <div key="a" style={{ display: "flex", gap: 6, justifyContent: "flex-end" }}>
            <Btn size="sm" variant="ghost" onClick={() => setModal({ kind: "edit", person: p })}>Change</Btn>
            {p.id !== me && <Btn size="sm" variant="ghost" onClick={() => setModal({ kind: "reset", person: p })}>Reset password</Btn>}
          </div>,
        ])}
        empty="Nobody yet."
      />
      {modal?.kind === "add" && <AddPerson roles={roles} onClose={() => setModal(null)} />}
      {modal?.kind === "edit" && <EditPerson person={modal.person} roles={roles} onClose={() => setModal(null)} />}
      {modal?.kind === "reset" && <ResetPassword person={modal.person} onClose={() => setModal(null)} />}
    </Card>
  );
}

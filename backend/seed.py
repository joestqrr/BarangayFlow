"""Fictional seed data for local demo. Never use real resident PII."""

from werkzeug.security import generate_password_hash

from extensions import db
from models import (
    DocumentRequirement,
    DocumentType,
    Role,
    User,
)

# Demo-only passwords (local development, fictional accounts).
DEMO_PASSWORDS = {
    "maria.santos@example.com": "Resident123!",
    "alex.rivera@example.com": "Staff123!",
    "admin@example.com": "Admin123!",
}


def seed_all():
    roles = {}
    for name, desc in [
        ("resident", "Barangay residents (self-register)"),
        ("staff", "Authorized barangay staff (provisioned)"),
        ("admin", "System administrators"),
    ]:
        role = Role.query.filter_by(name=name).first()
        if role is None:
            role = Role(name=name, description=desc)
            db.session.add(role)
            db.session.flush()
        roles[name] = role

    # Real scrypt hashes (Phase 4). Demo passwords are in DEMO_PASSWORDS above.
    fixtures = [
        ("maria.santos@example.com", "resident", "Maria Santos",
         "18 Sampaguita St., Brgy. Mabini", "0917 123 4567"),
        ("alex.rivera@example.com", "staff", None, None, None),
        ("admin@example.com", "admin", None, None, None),
    ]
    users = {}
    for email, role_name, full_name, address, contact in fixtures:
        user = User.query.filter_by(email=email).first()
        if user is None:
            user = User(
                email=email,
                password_hash=generate_password_hash(DEMO_PASSWORDS[email]),
                role_id=roles[role_name].id,
            )
            db.session.add(user)
            db.session.flush()
        elif user.password_hash.startswith("NOT_SET_PHASE4:"):
            # Upgrade placeholder hashes created by the Phase 3 seed.
            user.password_hash = generate_password_hash(DEMO_PASSWORDS[email])
            db.session.flush()
        users[email] = user
        if full_name and not getattr(user, "resident_profile", None):
            from models import ResidentProfile

            db.session.add(
                ResidentProfile(
                    user_id=user.id,
                    full_name=full_name,
                    address=address or "",
                    contact_number=contact,
                )
            )

    doc_types = [
        (
            "Barangay Clearance",
            "Official certification of good standing within the barangay.",
            "To be confirmed",
            "2-3 business days (to be confirmed with barangay)",
            "Bring original ID at pickup. Wait for Ready for Pickup notice.",
            [
                ("Valid government ID", "Photo or scanned copy", True),
                ("Proof of residency", "Utility bill or barangay ID", True),
                ("Purpose of request", "A short description is enough", True),
            ],
        ),
        (
            "Certificate of Residency",
            "Certifies residency at the stated address.",
            "To be confirmed",
            "To be confirmed with barangay",
            "Bring original ID at pickup.",
            [
                ("Valid government ID", "Photo or scanned copy", True),
                ("Address confirmation", "Utility bill or lease", True),
            ],
        ),
        (
            "Certificate of Indigency",
            "Certifies indigency status for assistance applications.",
            "To be confirmed",
            "To be confirmed with barangay",
            "Bring original ID at pickup.",
            [
                ("Valid government ID", "Photo or scanned copy", True),
                ("Brief purpose", "What the certificate is for", True),
            ],
        ),
    ]
    for name, desc, fee, proc, pickup, reqs in doc_types:
        dt = DocumentType.query.filter_by(name=name).first()
        if dt is None:
            dt = DocumentType(
                name=name,
                description=desc,
                fee_note=fee,
                processing_time_note=proc,
                pickup_note=pickup,
                is_active=True,
            )
            db.session.add(dt)
            db.session.flush()
        for i, (label, detail, required) in enumerate(reqs):
            exists = DocumentRequirement.query.filter_by(
                document_type_id=dt.id, label=label
            ).first()
            if exists is None:
                db.session.add(
                    DocumentRequirement(
                        document_type_id=dt.id,
                        label=label,
                        detail=detail,
                        is_required=required,
                        sort_order=i,
                    )
                )

    db.session.commit()
    return {"roles": len(roles), "users": len(users)}

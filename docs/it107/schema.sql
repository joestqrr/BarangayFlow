-- BarangayFlow IT 107 database dump
-- Student: 241-00032 (D1=3, D2=2)
-- Generated from alembic upgrade head + python -m seed on SQLite dev fallback.
-- PostgreSQL is the authoritative database; this dump is the portable submission copy.

BEGIN TRANSACTION;
CREATE TABLE activity_log (
	id INTEGER NOT NULL, 
	event_type VARCHAR(40) NOT NULL, 
	username_typed VARCHAR(255), 
	user_id INTEGER, 
	ip_address VARCHAR(64), 
	user_agent VARCHAR(500), 
	details TEXT, 
	created_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT fk_activity_log_user FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE SET NULL
);
CREATE TABLE alembic_version (
	version_num VARCHAR(32) NOT NULL, 
	CONSTRAINT alembic_version_pkc PRIMARY KEY (version_num)
);
INSERT INTO "alembic_version" VALUES('f3a9c2b71d05');
CREATE TABLE "audit_logs" (
	id INTEGER NOT NULL, 
	actor_user_id INTEGER, 
	action VARCHAR(100) NOT NULL, 
	request_id INTEGER, 
	details TEXT, 
	created_at DATETIME NOT NULL, 
	barangay_id INTEGER, 
	PRIMARY KEY (id), 
	CONSTRAINT fk_audit_logs_barangay_id_barangays FOREIGN KEY(barangay_id) REFERENCES barangays (id) ON DELETE RESTRICT, 
	FOREIGN KEY(request_id) REFERENCES document_requests (id) ON DELETE SET NULL, 
	FOREIGN KEY(actor_user_id) REFERENCES users (id) ON DELETE SET NULL
);
CREATE TABLE auth_questions (
	id INTEGER NOT NULL, 
	user_id INTEGER NOT NULL, 
	question_key INTEGER NOT NULL, 
	question_text VARCHAR(255) NOT NULL, 
	answer_hash VARCHAR(255) NOT NULL, 
	created_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT fk_auth_questions_user FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE, 
	CONSTRAINT uq_auth_questions_user_key UNIQUE (user_id, question_key)
);
INSERT INTO "auth_questions" VALUES(1,1,3,'Who was your favorite teacher in high school?','scrypt:32768:8:1$vssp8QgIBUYbQH7b$9ef40899f2cc482e170450af0d68549330ef64dbd55dbc4b6b80f00dc074053c355a0e6e551355eef01ebf7e0c2c3e976716e8f1e28229fbca51d9740aaab7de','2026-11-16 13:29:53.248683');
INSERT INTO "auth_questions" VALUES(2,1,6,'What was the first song you learned by heart?','scrypt:32768:8:1$DnKzM8CCgBTTObnJ$32675db219a75b016963735cabb13bca1d738e655f8545a334df078f83703eb1d624bccc0c98edde229aac18a9c8c05962d857d34911f06d6ffc7e77f8632dab','2026-11-16 13:29:53.248685');
INSERT INTO "auth_questions" VALUES(3,1,8,'What dish did you cook for the first time?','scrypt:32768:8:1$w05Z2eTZG68NKVu4$b2a6edbb6a86970c1941a375e66fde8638e7d6134cb5776c28e993e2aa5a17c39125a899581fb7a702613a06d78ed621d0365db749aa6f7d83285f74b398be5c','2026-11-16 13:29:53.248685');
INSERT INTO "auth_questions" VALUES(4,2,3,'Who was your favorite teacher in high school?','scrypt:32768:8:1$daW1MxrN0IR8RwhJ$4b6b0d092073a4fdc3ee8c319ff81644920d183aa45660271fbb56feeb50fded840ea8d45d4f1cc0e1c32878e2bdc80808540a7c2da24921f1886666e770cd6f','2026-11-16 13:29:53.632573');
INSERT INTO "auth_questions" VALUES(5,2,6,'What was the first song you learned by heart?','scrypt:32768:8:1$fOgglhXApjF6O5Tf$6bc3cf8aa4ed7f936fc52927b80ce752f57bbdb078f11994233ec52cac28355995b4810df8d9769bc3765e879c15276b764fd1fcc8b1e2e1cff9185f1627cdc0','2026-11-16 13:29:53.632574');
INSERT INTO "auth_questions" VALUES(6,2,8,'What dish did you cook for the first time?','scrypt:32768:8:1$eXlhf24KEmhKHMz4$a3dacdeb431faa41e45fb07d09ab5c3c74895e136f2c0632818dfb71f0f1b816530990789c92a1a09ff5ff013192754364519ba32767d4c03f3e50322a0405b7','2026-11-16 13:29:53.632575');
INSERT INTO "auth_questions" VALUES(7,3,3,'Who was your favorite teacher in high school?','scrypt:32768:8:1$IgNDAFss2455Qtrf$1a95fffece825965cb373f6333f11865fe30eec624bfdfcbba71aeb7dcb0f5fb3cfedf4f7e8427d43730a5e22dc314aeabdabf3586f9813898945a8f05681258','2026-11-16 13:29:54.002724');
INSERT INTO "auth_questions" VALUES(8,3,6,'What was the first song you learned by heart?','scrypt:32768:8:1$3mvKgQKdmORpGgqN$dfa0c0ee5895359039e96e3b69573133d34785baf77040a107852a70dd3e20bc91f48f55a8b426ed008ee0a80a4cd55a1363fd8b873f116d3e229638a1a73e8a','2026-11-16 13:29:54.002725');
INSERT INTO "auth_questions" VALUES(9,3,8,'What dish did you cook for the first time?','scrypt:32768:8:1$eDLrPHu6m8T4yAo8$ae8618ce99d8699ebd528f45ba4feb5b5158287144ee774a164c8ccea3b0f67e304784ad0e78367f82b4758549b7f37b36a6d7619a6c60013abea4bca67a42d5','2026-11-16 13:29:54.002726');
INSERT INTO "auth_questions" VALUES(10,4,3,'Who was your favorite teacher in high school?','scrypt:32768:8:1$1MRSCk1CGTaFJoLI$246e29f5538bee8e63f86a7fc7cbc2e8e044602a7624ebe0888e56271e207517145af619d69ac6c602439789f767a0cb2e35a3f027f0c5188df6e61fce0f2bc6','2026-11-16 13:29:54.374728');
INSERT INTO "auth_questions" VALUES(11,4,6,'What was the first song you learned by heart?','scrypt:32768:8:1$Ujx1hwk8yFmcFMj5$fe5a177ec009b889ab679a299e9ef43c651f5fd0c73efb6c7498e13ea8d825bccb6f513b0c471f495d06c4e9c029f04e228554282d0b9f57ccc09474315918a7','2026-11-16 13:29:54.374729');
INSERT INTO "auth_questions" VALUES(12,4,8,'What dish did you cook for the first time?','scrypt:32768:8:1$bt9kR3KkBNBel83f$0b2412f9a02abf5314f1424493d8b8940912ccef29ef94e426100f0e272d3d88934140e2e265beb188003a854e6602bf80003f0b067f5f5e517ab9c6cfbea73c','2026-11-16 13:29:54.374729');
INSERT INTO "auth_questions" VALUES(13,5,3,'Who was your favorite teacher in high school?','scrypt:32768:8:1$HzoAZgW5eGzOi4kH$a869be83d958412d2ec5f13eab7a9a451e765a57ea95fae4d34674be11c2dcb78522375161d656b30e9206022f96b1fb6affefe7ab45a643c1343b81604341c8','2026-11-16 13:29:54.869839');
INSERT INTO "auth_questions" VALUES(14,5,6,'What was the first song you learned by heart?','scrypt:32768:8:1$Aw6d2V1sDr0xqdqd$6ffddc401480b2c60270f8e1463f0f96dc3d7f418f6060a64281980077bffd6063ed5dfd81868ad647bf07437ae7343eeeeffd35ced938471efa07d14f60d8fc','2026-11-16 13:29:54.869840');
INSERT INTO "auth_questions" VALUES(15,5,8,'What dish did you cook for the first time?','scrypt:32768:8:1$djJSB9jQXCZuF4Io$ceab82d85c6236599ae7e19abbf5ad4ecc38028d8cc048c73d2b7a57b65c5936c7a4301126efb65db662d7f3b632ef760223236674f469db68e2baa6cd103b0a','2026-11-16 13:29:54.869841');
INSERT INTO "auth_questions" VALUES(16,6,3,'Who was your favorite teacher in high school?','scrypt:32768:8:1$9V9RdieqFL7i39ZD$a2f36ff40eaa6888fab82c1311f6297f80154acb47bb83e477aa868368cd334aa8ab01b35a727e1ca9f4d50cb3c69735dcde1f64f516d88ab739a00706c8ad53','2026-11-16 13:29:55.272211');
INSERT INTO "auth_questions" VALUES(17,6,6,'What was the first song you learned by heart?','scrypt:32768:8:1$TE281LbovPlAPABH$62c519a48e3e5e480aeeae993cd5ab4a1dc95bd5129967a4940ec4002006c849ccd2bc28699aebb005115c5910c00fb8460f272ef0d0986faa28f0a7018e0231','2026-11-16 13:29:55.272215');
INSERT INTO "auth_questions" VALUES(18,6,8,'What dish did you cook for the first time?','scrypt:32768:8:1$FCFuC0cHWwVDxOAo$3b91c4b7a2d7f639a21b3a523038ec09cc8c5728c772b1cf0928f30f872d5222acfef75b44a0f77f466576631c47ca30ecea17f073c481d09ccbd757d54326fa','2026-11-16 13:29:55.272216');
CREATE TABLE barangays (
	id INTEGER NOT NULL, 
	name VARCHAR(150) NOT NULL, 
	slug VARCHAR(80) NOT NULL, 
	psgc_code VARCHAR(12), 
	city_municipality VARCHAR(120) NOT NULL, 
	province VARCHAR(120) NOT NULL, 
	region VARCHAR(120), 
	address TEXT, 
	public_contact VARCHAR(255), 
	logo_url VARCHAR(500), 
	office_hours TEXT, 
	is_active BOOLEAN NOT NULL, 
	accepting_registrations BOOLEAN NOT NULL, 
	reference_prefix VARCHAR(12) NOT NULL, 
	verification_policy JSON, 
	workflow_config JSON, 
	created_at DATETIME NOT NULL, 
	updated_at DATETIME NOT NULL, 
	PRIMARY KEY (id)
);
INSERT INTO "barangays" VALUES(1,'Poblacion 9','poblacion-9-cabadbaran','160203032','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,1,'POB9','{"mode": "all", "required_document_type_ids": [], "accepted_id_types": ["PhilID", "Driver''s License", "Postal ID", "Barangay ID"], "address_match_level": "municipality", "require_id_back": false, "require_selfie": false, "require_proof_of_residency": true, "precheck_enabled": false, "retention_days": 90, "policy_version": 1}','{"status_labels": {"Submitted": "Submitted", "Under Review": "For Review", "Needs Correction": "Needs Correction", "Processing": "Processing", "Ready for Pickup": "Ready for Claim", "Completed": "Completed", "Rejected": "Rejected", "Cancelled": "Cancelled"}, "cancellation_enabled": true, "disabled_transitions": [], "required_remarks": {"Submitted": false, "Under Review": false, "Needs Correction": true, "Processing": false, "Ready for Pickup": false, "Completed": false, "Rejected": true, "Cancelled": false}}','2026-11-16 13:29:51.118459','2026-11-16 13:29:55.314046');
INSERT INTO "barangays" VALUES(2,'Antonio Luna','antonio-luna-cabadbaran','160203002','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.756403','2026-11-16 13:29:52.756406');
INSERT INTO "barangays" VALUES(3,'Bay-ang','bay-ang-cabadbaran','160203005','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,1,'BAY',NULL,NULL,'2026-11-16 13:29:52.757165','2026-11-16 13:29:52.757167');
INSERT INTO "barangays" VALUES(4,'Bayabas','bayabas-cabadbaran','160203006','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.757681','2026-11-16 13:29:52.757682');
INSERT INTO "barangays" VALUES(5,'Caasinan','caasinan-cabadbaran','160203007','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.758197','2026-11-16 13:29:52.758198');
INSERT INTO "barangays" VALUES(6,'Cabinet','cabinet-cabadbaran','160203009','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.758669','2026-11-16 13:29:52.758670');
INSERT INTO "barangays" VALUES(7,'Calamba','calamba-cabadbaran','160203010','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.759116','2026-11-16 13:29:52.759117');
INSERT INTO "barangays" VALUES(8,'Calibunan','calibunan-cabadbaran','160203011','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.759555','2026-11-16 13:29:52.759557');
INSERT INTO "barangays" VALUES(9,'Comagascas','comagascas-cabadbaran','160203012','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.760090','2026-11-16 13:29:52.760091');
INSERT INTO "barangays" VALUES(10,'Concepcion','concepcion-cabadbaran','160203013','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.760586','2026-11-16 13:29:52.760587');
INSERT INTO "barangays" VALUES(11,'Del Pilar','del-pilar-cabadbaran','160203014','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.761090','2026-11-16 13:29:52.761091');
INSERT INTO "barangays" VALUES(12,'Katugasan','katugasan-cabadbaran','160203016','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.761550','2026-11-16 13:29:52.761551');
INSERT INTO "barangays" VALUES(13,'Kauswagan','kauswagan-cabadbaran','160203017','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.762054','2026-11-16 13:29:52.762055');
INSERT INTO "barangays" VALUES(14,'La Union','la-union-cabadbaran','160203018','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,1,'LAU','{"mode": "none", "required_document_type_ids": [], "accepted_id_types": ["PhilID", "Driver''s License", "Postal ID", "Barangay ID"], "address_match_level": "municipality", "require_id_back": false, "require_selfie": false, "require_proof_of_residency": false, "precheck_enabled": false, "retention_days": null, "policy_version": 1}','{"status_labels": {"Submitted": "Submitted", "Under Review": "Under Review", "Needs Correction": "Needs Correction", "Processing": "Processing", "Ready for Pickup": "Ready for Pickup", "Completed": "Completed", "Rejected": "Rejected", "Cancelled": "Cancelled"}, "cancellation_enabled": false, "disabled_transitions": [], "required_remarks": {"Submitted": false, "Under Review": false, "Needs Correction": true, "Processing": true, "Ready for Pickup": false, "Completed": false, "Rejected": true, "Cancelled": false}}','2026-11-16 13:29:52.762601','2026-11-16 13:29:55.314049');
INSERT INTO "barangays" VALUES(15,'Mabini','mabini-cabadbaran','160203019','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.763184','2026-11-16 13:29:52.763187');
INSERT INTO "barangays" VALUES(16,'Poblacion 1','poblacion-1-cabadbaran','160203021','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.763662','2026-11-16 13:29:52.763663');
INSERT INTO "barangays" VALUES(17,'Poblacion 2','poblacion-2-cabadbaran','160203025','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.764164','2026-11-16 13:29:52.764166');
INSERT INTO "barangays" VALUES(18,'Poblacion 3','poblacion-3-cabadbaran','160203026','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.764948','2026-11-16 13:29:52.764952');
INSERT INTO "barangays" VALUES(19,'Poblacion 4','poblacion-4-cabadbaran','160203027','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,1,'POB4',NULL,NULL,'2026-11-16 13:29:52.765542','2026-11-16 13:29:52.765545');
INSERT INTO "barangays" VALUES(20,'Poblacion 5','poblacion-5-cabadbaran','160203028','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.766155','2026-11-16 13:29:52.766156');
INSERT INTO "barangays" VALUES(21,'Poblacion 6','poblacion-6-cabadbaran','160203029','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.766658','2026-11-16 13:29:52.766659');
INSERT INTO "barangays" VALUES(22,'Poblacion 7','poblacion-7-cabadbaran','160203030','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.767209','2026-11-16 13:29:52.767211');
INSERT INTO "barangays" VALUES(23,'Poblacion 8','poblacion-8-cabadbaran','160203031','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.767740','2026-11-16 13:29:52.767742');
INSERT INTO "barangays" VALUES(24,'Poblacion 10','poblacion-10-cabadbaran','160203022','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.768544','2026-11-16 13:29:52.768545');
INSERT INTO "barangays" VALUES(25,'Poblacion 11','poblacion-11-cabadbaran','160203023','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.769113','2026-11-16 13:29:52.769115');
INSERT INTO "barangays" VALUES(26,'Poblacion 12','poblacion-12-cabadbaran','160203024','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.769725','2026-11-16 13:29:52.769727');
INSERT INTO "barangays" VALUES(27,'Puting Bato','puting-bato-cabadbaran','160203033','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.770189','2026-11-16 13:29:52.770190');
INSERT INTO "barangays" VALUES(28,'Sanghan','sanghan-cabadbaran','160203037','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,1,'SNGH',NULL,NULL,'2026-11-16 13:29:52.770652','2026-11-16 13:29:52.770653');
INSERT INTO "barangays" VALUES(29,'Soriano','soriano-cabadbaran','160203038','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.771083','2026-11-16 13:29:52.771084');
INSERT INTO "barangays" VALUES(30,'Tolosa','tolosa-cabadbaran','160203040','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.771503','2026-11-16 13:29:52.771504');
INSERT INTO "barangays" VALUES(31,'Mahaba','mahaba-cabadbaran','160203041','Cabadbaran City','Agusan del Norte','Caraga (Region XIII)',NULL,NULL,NULL,NULL,1,0,'BF',NULL,NULL,'2026-11-16 13:29:52.771932','2026-11-16 13:29:52.771933');
CREATE TABLE "document_requests" (
	id INTEGER NOT NULL, 
	reference_number VARCHAR(32) NOT NULL, 
	resident_user_id INTEGER NOT NULL, 
	document_type_id INTEGER NOT NULL, 
	purpose TEXT NOT NULL, 
	request_type VARCHAR(100), 
	status VARCHAR(50) NOT NULL, 
	staff_remarks TEXT, 
	pickup_instructions TEXT, 
	created_at DATETIME NOT NULL, 
	updated_at DATETIME NOT NULL, 
	client_token VARCHAR(64), 
	barangay_id INTEGER NOT NULL, 
	document_type_version_id INTEGER NOT NULL, 
	form_data JSON, 
	terms_snapshot JSON NOT NULL, 
	document_type_name_snapshot VARCHAR(150), 
	requirements_complete BOOLEAN DEFAULT 0 NOT NULL, verification_policy_version INTEGER, 
	PRIMARY KEY (id), 
	CONSTRAINT uq_requests_resident_client_token UNIQUE (resident_user_id, client_token), 
	CONSTRAINT fk_document_requests_barangay_id_barangays FOREIGN KEY(barangay_id) REFERENCES barangays (id) ON DELETE RESTRICT, 
	CONSTRAINT fk_document_requests_document_type_version_id FOREIGN KEY(document_type_version_id) REFERENCES document_type_versions (id) ON DELETE RESTRICT, 
	FOREIGN KEY(document_type_id) REFERENCES document_types (id) ON DELETE RESTRICT, 
	FOREIGN KEY(resident_user_id) REFERENCES users (id) ON DELETE CASCADE
);
CREATE TABLE document_requirements (
	id INTEGER NOT NULL, 
	document_type_id INTEGER NOT NULL, 
	label VARCHAR(255) NOT NULL, 
	detail VARCHAR(255), 
	is_required BOOLEAN NOT NULL, 
	sort_order INTEGER NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(document_type_id) REFERENCES document_types (id) ON DELETE CASCADE
);
CREATE TABLE document_type_versions (
	id INTEGER NOT NULL, 
	document_type_id INTEGER NOT NULL, 
	version_number INTEGER NOT NULL, 
	status VARCHAR(20) NOT NULL, 
	name VARCHAR(150) NOT NULL, 
	description TEXT, 
	fee_note VARCHAR(255), 
	processing_time_note VARCHAR(255), 
	eligibility_note TEXT, 
	pickup_note TEXT, 
	instructions TEXT, 
	schema JSON NOT NULL, 
	created_by_user_id INTEGER, 
	published_by_user_id INTEGER, 
	created_at DATETIME NOT NULL, 
	published_at DATETIME, 
	PRIMARY KEY (id), 
	CONSTRAINT fk_document_type_versions_document_type_id FOREIGN KEY(document_type_id) REFERENCES document_types (id) ON DELETE CASCADE, 
	CONSTRAINT fk_document_type_versions_created_by_user_id FOREIGN KEY(created_by_user_id) REFERENCES users (id) ON DELETE SET NULL, 
	CONSTRAINT fk_document_type_versions_published_by_user_id FOREIGN KEY(published_by_user_id) REFERENCES users (id) ON DELETE SET NULL, 
	CONSTRAINT uq_document_type_versions_number UNIQUE (document_type_id, version_number)
);
INSERT INTO "document_type_versions" VALUES(1,1,1,'published','Barangay Clearance','Official certification of good standing within Barangay Poblacion 9.','PHP 50.00 (demo; confirm with the barangay)','2-3 business days','Residents of Barangay Poblacion 9 only.','Bring an original ID at pickup. Wait for the Ready for Pickup notice.','Answer every required field, then attach a clear photo of your ID after submitting.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Employment", "Scholarship", "Business permit", "Other"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "years_of_residency", "type": "number", "label": "Years of residency", "required": true}, {"key": "birthdate", "type": "date", "label": "Birthdate", "required": true}, {"key": "information_is_true", "type": "checkbox", "label": "I certify the information above is true", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency", "required": false, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.272688','2026-11-16 13:29:55.272688');
INSERT INTO "document_type_versions" VALUES(2,2,1,'published','Certificate of Residency','Certifies residency at the stated address in Poblacion 9.','PHP 30.00 (demo; confirm with the barangay)','1-2 business days','Residents of Barangay Poblacion 9 only.','Bring an original ID at pickup.','Attach proof of residency after submitting.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["School enrollment", "Employment", "Government assistance"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "months_of_residency", "type": "number", "label": "Months of residency", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency (bill or barangay ID)", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.272688','2026-11-16 13:29:55.272688');
INSERT INTO "document_type_versions" VALUES(3,3,1,'published','Certificate of Indigency','Certifies indigency status for assistance applications.','Free (demo; confirm with the barangay)','3-5 business days','Low-income residents of Barangay Poblacion 9.','Bring an original ID at pickup.','Attach a valid ID after submitting.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Medical assistance", "Educational assistance", "Other"]}, {"key": "monthly_income", "type": "number", "label": "Monthly household income (PHP)", "required": true}, {"key": "household_size", "type": "number", "label": "Number of people in the household", "required": false}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.272688','2026-11-16 13:29:55.272688');
INSERT INTO "document_type_versions" VALUES(4,3,2,'draft','Certificate of Indigency','Certifies indigency status for assistance applications.','Free','2 business days','Low-income residents of Barangay Poblacion 9.','Bring an original ID at pickup.','Attach a valid ID after submitting. Draft: faster processing.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Medical assistance", "Educational assistance", "Other"]}, {"key": "monthly_income", "type": "number", "label": "Monthly household income (PHP)", "required": true}, {"key": "household_size", "type": "number", "label": "Number of people in the household", "required": true}, {"key": "purok", "type": "text", "label": "Purok or sitio", "required": false, "max_length": 120}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "income_certificate", "label": "Barangay income certificate (optional)", "required": false, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.272688',NULL);
INSERT INTO "document_type_versions" VALUES(5,4,1,'published','Barangay Clearance','Official certification of good standing within Barangay Poblacion 9.','PHP 50.00 (demo; confirm with the barangay)','2-3 business days','Residents of Barangay Poblacion 9 only.','Bring an original ID at pickup. Wait for the Ready for Pickup notice.','Answer every required field, then attach a clear photo of your ID after submitting.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Employment", "Scholarship", "Business permit", "Other"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "years_of_residency", "type": "number", "label": "Years of residency", "required": true}, {"key": "birthdate", "type": "date", "label": "Birthdate", "required": true}, {"key": "information_is_true", "type": "checkbox", "label": "I certify the information above is true", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency", "required": false, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.285501','2026-11-16 13:29:55.285501');
INSERT INTO "document_type_versions" VALUES(6,5,1,'published','Certificate of Residency','Certifies residency at the stated address in Poblacion 9.','PHP 30.00 (demo; confirm with the barangay)','1-2 business days','Residents of Barangay Poblacion 9 only.','Bring an original ID at pickup.','Attach proof of residency after submitting.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["School enrollment", "Employment", "Government assistance"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "months_of_residency", "type": "number", "label": "Months of residency", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency (bill or barangay ID)", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.285501','2026-11-16 13:29:55.285501');
INSERT INTO "document_type_versions" VALUES(7,6,1,'published','Certificate of Indigency','Certifies indigency status for assistance applications.','Free (demo; confirm with the barangay)','3-5 business days','Low-income residents of Barangay Poblacion 9.','Bring an original ID at pickup.','Attach a valid ID after submitting.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Medical assistance", "Educational assistance", "Other"]}, {"key": "monthly_income", "type": "number", "label": "Monthly household income (PHP)", "required": true}, {"key": "household_size", "type": "number", "label": "Number of people in the household", "required": false}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.285501','2026-11-16 13:29:55.285501');
INSERT INTO "document_type_versions" VALUES(8,7,1,'published','Barangay Clearance','Barangay La Union clearance for employment and local transactions.','PHP 75.00 (demo; confirm with the barangay)','Same day if filed before 2:00 PM','Residents of Barangay La Union only.','Claim at the barangay hall window 2.','La Union requires a cedula copy and a photo of your barangay ID.','{"version": 1, "fields": [{"key": "purpose", "type": "text", "label": "Purpose of request", "required": true, "max_length": 120}, {"key": "contact_number", "type": "text", "label": "Contact number", "required": true, "max_length": 30}, {"key": "years_in_barangay", "type": "number", "label": "Years living in La Union", "required": false}, {"key": "release_mode", "type": "select", "label": "How will you claim it?", "required": true, "options": ["Pick up at barangay hall", "Authorized representative"]}], "attachments": [{"key": "barangay_id_photo", "label": "Photo of your barangay ID", "required": true, "max_mb": 3, "accept": ["jpg", "jpeg", "png"]}, {"key": "cedula_copy", "label": "Copy of your cedula", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.289239','2026-11-16 13:29:55.289239');
INSERT INTO "document_type_versions" VALUES(9,8,1,'published','Certificate of Residency','Certifies residency in Barangay La Union.','PHP 40.00 (demo; confirm with the barangay)','2 business days','Residents of Barangay La Union only.','Claim at the barangay hall.','No file upload is required for residency in La Union.','{"version": 1, "fields": [{"key": "complete_address", "type": "text", "label": "Complete address", "required": true, "max_length": 200}, {"key": "years_of_residency", "type": "number", "label": "Years of residency", "required": true}], "attachments": [{"key": "supporting_document", "label": "Supporting document (optional)", "required": false, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.289239','2026-11-16 13:29:55.289239');
INSERT INTO "document_type_versions" VALUES(10,9,1,'published','Certificate of Indigency','Certifies indigency for assistance in Barangay La Union.','Free (demo; confirm with the barangay)','3 business days','Low-income residents of Barangay La Union.','Claim at the barangay hall.','Attach a valid ID after submitting.','{"version": 1, "fields": [{"key": "household_income", "type": "number", "label": "Monthly household income (PHP)", "required": true}, {"key": "household_size", "type": "number", "label": "Number of people in the household", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.289239','2026-11-16 13:29:55.289239');
INSERT INTO "document_type_versions" VALUES(11,10,1,'published','Barangay Clearance','Official certification of good standing within Barangay Poblacion 9.','PHP 50.00 (demo; confirm with the barangay)','2-3 business days','Residents of Barangay Poblacion 9 only.','Bring an original ID at pickup. Wait for the Ready for Pickup notice.','Answer every required field, then attach a clear photo of your ID after submitting.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Employment", "Scholarship", "Business permit", "Other"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "years_of_residency", "type": "number", "label": "Years of residency", "required": true}, {"key": "birthdate", "type": "date", "label": "Birthdate", "required": true}, {"key": "information_is_true", "type": "checkbox", "label": "I certify the information above is true", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency", "required": false, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.292767','2026-11-16 13:29:55.292767');
INSERT INTO "document_type_versions" VALUES(12,11,1,'published','Certificate of Residency','Certifies residency at the stated address in Poblacion 9.','PHP 30.00 (demo; confirm with the barangay)','1-2 business days','Residents of Barangay Poblacion 9 only.','Bring an original ID at pickup.','Attach proof of residency after submitting.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["School enrollment", "Employment", "Government assistance"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "months_of_residency", "type": "number", "label": "Months of residency", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency (bill or barangay ID)", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.292767','2026-11-16 13:29:55.292767');
INSERT INTO "document_type_versions" VALUES(13,12,1,'published','Certificate of Indigency','Certifies indigency status for assistance applications.','Free (demo; confirm with the barangay)','3-5 business days','Low-income residents of Barangay Poblacion 9.','Bring an original ID at pickup.','Attach a valid ID after submitting.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Medical assistance", "Educational assistance", "Other"]}, {"key": "monthly_income", "type": "number", "label": "Monthly household income (PHP)", "required": true}, {"key": "household_size", "type": "number", "label": "Number of people in the household", "required": false}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.292767','2026-11-16 13:29:55.292767');
INSERT INTO "document_type_versions" VALUES(14,13,1,'published','Barangay Clearance','Official certification of good standing within Barangay Poblacion 9.','PHP 50.00 (demo; confirm with the barangay)','2-3 business days','Residents of Barangay Poblacion 9 only.','Bring an original ID at pickup. Wait for the Ready for Pickup notice.','Answer every required field, then attach a clear photo of your ID after submitting.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Employment", "Scholarship", "Business permit", "Other"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "years_of_residency", "type": "number", "label": "Years of residency", "required": true}, {"key": "birthdate", "type": "date", "label": "Birthdate", "required": true}, {"key": "information_is_true", "type": "checkbox", "label": "I certify the information above is true", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency", "required": false, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.296424','2026-11-16 13:29:55.296424');
INSERT INTO "document_type_versions" VALUES(15,14,1,'published','Certificate of Residency','Certifies residency at the stated address in Poblacion 9.','PHP 30.00 (demo; confirm with the barangay)','1-2 business days','Residents of Barangay Poblacion 9 only.','Bring an original ID at pickup.','Attach proof of residency after submitting.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["School enrollment", "Employment", "Government assistance"]}, {"key": "complete_address", "type": "textarea", "label": "Complete address in the barangay", "required": true, "max_length": 200}, {"key": "months_of_residency", "type": "number", "label": "Months of residency", "required": true}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}, {"key": "proof_of_residency", "label": "Proof of residency (bill or barangay ID)", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.296424','2026-11-16 13:29:55.296424');
INSERT INTO "document_type_versions" VALUES(16,15,1,'published','Certificate of Indigency','Certifies indigency status for assistance applications.','Free (demo; confirm with the barangay)','3-5 business days','Low-income residents of Barangay Poblacion 9.','Bring an original ID at pickup.','Attach a valid ID after submitting.','{"version": 1, "fields": [{"key": "purpose", "type": "select", "label": "Purpose of request", "required": true, "options": ["Medical assistance", "Educational assistance", "Other"]}, {"key": "monthly_income", "type": "number", "label": "Monthly household income (PHP)", "required": true}, {"key": "household_size", "type": "number", "label": "Number of people in the household", "required": false}], "attachments": [{"key": "valid_id", "label": "Valid government ID", "required": true, "max_mb": 5, "accept": ["jpg", "jpeg", "png", "pdf"]}]}',NULL,NULL,'2026-11-16 13:29:55.296424','2026-11-16 13:29:55.296424');
CREATE TABLE "document_types" (
	id INTEGER NOT NULL, 
	barangay_id INTEGER NOT NULL, 
	name VARCHAR(150) NOT NULL, 
	is_active BOOLEAN NOT NULL, 
	published_version_id INTEGER, 
	created_at DATETIME NOT NULL, 
	updated_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT fk_document_types_barangay_id_barangays FOREIGN KEY(barangay_id) REFERENCES barangays (id) ON DELETE RESTRICT, 
	CONSTRAINT uq_document_types_barangay_name UNIQUE (barangay_id, name)
);
INSERT INTO "document_types" VALUES(1,1,'Barangay Clearance',1,1,'2026-11-16 13:29:55.274920','2026-11-16 13:29:55.280316');
INSERT INTO "document_types" VALUES(2,1,'Certificate of Residency',1,2,'2026-11-16 13:29:55.280493','2026-11-16 13:29:55.281880');
INSERT INTO "document_types" VALUES(3,1,'Certificate of Indigency',1,3,'2026-11-16 13:29:55.282005','2026-11-16 13:29:55.285128');
INSERT INTO "document_types" VALUES(4,19,'Barangay Clearance',1,5,'2026-11-16 13:29:55.286011','2026-11-16 13:29:55.287215');
INSERT INTO "document_types" VALUES(5,19,'Certificate of Residency',1,6,'2026-11-16 13:29:55.287289','2026-11-16 13:29:55.288513');
INSERT INTO "document_types" VALUES(6,19,'Certificate of Indigency',1,7,'2026-11-16 13:29:55.288579','2026-11-16 13:29:55.289701');
INSERT INTO "document_types" VALUES(7,14,'Barangay Clearance',1,8,'2026-11-16 13:29:55.289762','2026-11-16 13:29:55.290888');
INSERT INTO "document_types" VALUES(8,14,'Certificate of Residency',1,9,'2026-11-16 13:29:55.290951','2026-11-16 13:29:55.292049');
INSERT INTO "document_types" VALUES(9,14,'Certificate of Indigency',1,10,'2026-11-16 13:29:55.292110','2026-11-16 13:29:55.293230');
INSERT INTO "document_types" VALUES(10,28,'Barangay Clearance',1,11,'2026-11-16 13:29:55.293290','2026-11-16 13:29:55.294531');
INSERT INTO "document_types" VALUES(11,28,'Certificate of Residency',1,12,'2026-11-16 13:29:55.294596','2026-11-16 13:29:55.295720');
INSERT INTO "document_types" VALUES(12,28,'Certificate of Indigency',1,13,'2026-11-16 13:29:55.295782','2026-11-16 13:29:55.296892');
INSERT INTO "document_types" VALUES(13,3,'Barangay Clearance',1,14,'2026-11-16 13:29:55.296952','2026-11-16 13:29:55.298146');
INSERT INTO "document_types" VALUES(14,3,'Certificate of Residency',1,15,'2026-11-16 13:29:55.298228','2026-11-16 13:29:55.299511');
INSERT INTO "document_types" VALUES(15,3,'Certificate of Indigency',1,16,'2026-11-16 13:29:55.299576','2026-11-16 13:29:55.307396');
CREATE TABLE identity_verifications (
	id INTEGER NOT NULL, 
	user_id INTEGER NOT NULL, 
	barangay_id INTEGER NOT NULL, 
	policy_version INTEGER, 
	status VARCHAR(30) NOT NULL, 
	id_type VARCHAR(80), 
	id_front_path VARCHAR(500), 
	id_back_path VARCHAR(500), 
	selfie_path VARCHAR(500), 
	proof_of_residency_path VARCHAR(500), 
	id_number_hmac VARCHAR(128), 
	id_number_last4 VARCHAR(4), 
	extracted_fields JSON, 
	match_score INTEGER, 
	match_details JSON, 
	reviewer_user_id INTEGER, 
	reviewed_at DATETIME, 
	decision_reason TEXT, 
	submitted_at DATETIME NOT NULL, 
	created_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT fk_identity_verifications_user FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE, 
	CONSTRAINT fk_identity_verifications_barangay FOREIGN KEY(barangay_id) REFERENCES barangays (id) ON DELETE RESTRICT, 
	CONSTRAINT fk_identity_verifications_reviewer FOREIGN KEY(reviewer_user_id) REFERENCES users (id) ON DELETE SET NULL
);
CREATE TABLE ip_blocks (
	id INTEGER NOT NULL, 
	ip_address VARCHAR(64) NOT NULL, 
	failures INTEGER DEFAULT 0 NOT NULL, 
	blocked_until DATETIME NOT NULL, 
	created_at DATETIME NOT NULL, 
	updated_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT uq_ip_blocks_address UNIQUE (ip_address)
);
CREATE TABLE login_attempts (
	id INTEGER NOT NULL, 
	user_id INTEGER, 
	username_typed VARCHAR(255), 
	ip_address VARCHAR(64), 
	user_agent VARCHAR(500), 
	success BOOLEAN DEFAULT (0) NOT NULL, 
	reason VARCHAR(40), 
	created_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT fk_login_attempts_user FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE SET NULL
);
CREATE TABLE "notifications" (
	id INTEGER NOT NULL, 
	user_id INTEGER NOT NULL, 
	request_id INTEGER, 
	title VARCHAR(255) NOT NULL, 
	body TEXT NOT NULL, 
	is_read BOOLEAN NOT NULL, 
	created_at DATETIME NOT NULL, 
	barangay_id INTEGER NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT fk_notifications_barangay_id_barangays FOREIGN KEY(barangay_id) REFERENCES barangays (id) ON DELETE RESTRICT, 
	FOREIGN KEY(request_id) REFERENCES document_requests (id) ON DELETE CASCADE, 
	FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE
);
CREATE TABLE otp_codes (
	id INTEGER NOT NULL, 
	user_id INTEGER NOT NULL, 
	purpose VARCHAR(20) NOT NULL, 
	code_hash VARCHAR(255) NOT NULL, 
	challenge VARCHAR(64) NOT NULL, 
	expires_at DATETIME NOT NULL, 
	attempts INTEGER DEFAULT 0 NOT NULL, 
	used_at DATETIME, 
	created_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT fk_otp_codes_user FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE, 
	CONSTRAINT uq_otp_codes_challenge UNIQUE (challenge)
);
CREATE TABLE password_history (
	id INTEGER NOT NULL, 
	user_id INTEGER NOT NULL, 
	password_hash VARCHAR(255) NOT NULL, 
	created_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT fk_password_history_user FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE
);
INSERT INTO "password_history" VALUES(1,1,'scrypt:32768:8:1$FicHAlkY7wOFTIkQ$f25564810d4e50b1276aa31411e8e72d3df39fdc55e7c60229a72240be95d96f486a5ee26893e1d24260f2aaa3b2a1828b8226bfde2b63abf3744144ddf8edaf','2026-11-16 13:29:53.249290');
INSERT INTO "password_history" VALUES(2,2,'scrypt:32768:8:1$kTAqA7JVtk4tEUak$166ce475fe1a60e077ac146745e77f28e0c29bc5a2f2366ed1cab9c5ea5b984ecbd7700b66e4dd86021177721b227423ba5fd55ca369f8716bdcd69e1de82305','2026-11-16 13:29:53.632848');
INSERT INTO "password_history" VALUES(3,3,'scrypt:32768:8:1$j0L1p3Oqh2eTDrtF$827fa7e26ef8e7616c6f7c8a4d5fdb78af7e7cbd6b8cea025940261d307ae61bd89acf10dbc755a1d135df360176d450b22659e0832742e5ee32cdb9c08cc42b','2026-11-16 13:29:54.002955');
INSERT INTO "password_history" VALUES(4,4,'scrypt:32768:8:1$O5T81XwLy8fchxh7$fb25821fc9b17808d41f703aab6d132a655664e35a7f9db101ebe6165c5bb215b5d213368bcc4befc2590b55eeef15e26299ce760f4dac60fb1a8e5e5e1e37cc','2026-11-16 13:29:54.374909');
INSERT INTO "password_history" VALUES(5,5,'scrypt:32768:8:1$w467Um73teKlfUCR$b1d02fcee1d7a024651a5166c4ba2d423f08381568ddceba8510366fb70d538d4951025f802f62e29e56da6cc639113462c621028a610e291c9ca52b62aab2aa','2026-11-16 13:29:54.870088');
INSERT INTO "password_history" VALUES(6,6,'scrypt:32768:8:1$7raId1W1utCPniDi$acb516dabcd430a87b66d9d18583301cd45a117c563a4595d283fb5ee48bc61c34232f9e3ca7cb6d0d0b87b45f8deb420cae9be969eb2c092b80a42647490a87','2026-11-16 13:29:55.272522');
CREATE TABLE request_attachments (
	id INTEGER NOT NULL, 
	request_id INTEGER NOT NULL, 
	file_name VARCHAR(255) NOT NULL, 
	mime_type VARCHAR(100) NOT NULL, 
	size_bytes INTEGER NOT NULL, 
	storage_path VARCHAR(500) NOT NULL, 
	uploaded_by_user_id INTEGER, 
	created_at DATETIME NOT NULL, requirement_key VARCHAR(80), 
	PRIMARY KEY (id), 
	FOREIGN KEY(request_id) REFERENCES document_requests (id) ON DELETE CASCADE, 
	FOREIGN KEY(uploaded_by_user_id) REFERENCES users (id) ON DELETE SET NULL
);
CREATE TABLE request_status_history (
	id INTEGER NOT NULL, 
	request_id INTEGER NOT NULL, 
	actor_user_id INTEGER, 
	prev_status VARCHAR(50), 
	new_status VARCHAR(50) NOT NULL, 
	remarks TEXT, 
	created_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	FOREIGN KEY(actor_user_id) REFERENCES users (id) ON DELETE SET NULL, 
	FOREIGN KEY(request_id) REFERENCES document_requests (id) ON DELETE CASCADE
);
CREATE TABLE resident_profiles (
	id INTEGER NOT NULL, 
	user_id INTEGER NOT NULL, 
	full_name VARCHAR(255) NOT NULL, 
	address TEXT NOT NULL, 
	contact_number VARCHAR(50), 
	created_at DATETIME NOT NULL, 
	updated_at DATETIME NOT NULL, birthdate DATE, purok VARCHAR(120), street VARCHAR(50), barangay_name VARCHAR(50), municipality VARCHAR(50), province VARCHAR(50), country VARCHAR(50), zip_code VARCHAR(4), civil_status VARCHAR(20), purok_zone VARCHAR(20), years_of_residency INTEGER, household_size INTEGER, government_id_encrypted TEXT, government_id_last4 VARCHAR(4), government_id_type VARCHAR(32), 
	PRIMARY KEY (id), 
	FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE, 
	UNIQUE (user_id)
);
INSERT INTO "resident_profiles" VALUES(1,1,'Maria Santos','18 Sampaguita St., Poblacion 9','0917 123 4567','2026-11-16 13:29:53.249784','2026-11-16 13:29:53.249785',NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL);
INSERT INTO "resident_profiles" VALUES(2,4,'Lito Manalo','7 Mabini St., La Union','0918 222 3333','2026-11-16 13:29:54.374984','2026-11-16 13:29:54.374986',NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL);
CREATE TABLE roles (
	id INTEGER NOT NULL, 
	name VARCHAR(50) NOT NULL, 
	description VARCHAR(255), 
	PRIMARY KEY (id), 
	UNIQUE (name)
);
INSERT INTO "roles" VALUES(1,'super_admin','Platform administrators (no barangay)');
INSERT INTO "roles" VALUES(2,'resident','Barangay residents (self-register)');
INSERT INTO "roles" VALUES(3,'staff','Authorized barangay staff (provisioned)');
INSERT INTO "roles" VALUES(4,'admin','Barangay administrators');
CREATE TABLE security_flags (
	id INTEGER NOT NULL, 
	pattern VARCHAR(40) NOT NULL, 
	severity VARCHAR(10) NOT NULL, 
	target VARCHAR(255) NOT NULL, 
	details TEXT, 
	flag_date DATE NOT NULL, 
	created_at DATETIME NOT NULL, 
	PRIMARY KEY (id), 
	CONSTRAINT uq_security_flags_day UNIQUE (pattern, target, flag_date)
);
CREATE TABLE security_sessions (
	id VARCHAR(64) NOT NULL, 
	user_id INTEGER NOT NULL, 
	purpose VARCHAR(20) DEFAULT 'session' NOT NULL, 
	csrf_token VARCHAR(64) NOT NULL, 
	ip_address VARCHAR(64), 
	user_agent VARCHAR(500), 
	created_at DATETIME NOT NULL, 
	last_seen_at DATETIME NOT NULL, 
	expires_at DATETIME, 
	revoked_at DATETIME, 
	PRIMARY KEY (id), 
	CONSTRAINT fk_security_sessions_user FOREIGN KEY(user_id) REFERENCES users (id) ON DELETE CASCADE
);
CREATE TABLE "users" (
	id INTEGER NOT NULL, 
	email VARCHAR(255) NOT NULL, 
	password_hash VARCHAR(255) NOT NULL, 
	role_id INTEGER NOT NULL, 
	is_active BOOLEAN NOT NULL, 
	created_at DATETIME NOT NULL, 
	updated_at DATETIME NOT NULL, 
	barangay_id INTEGER, 
	permissions JSON, 
	verification_status VARCHAR(30) DEFAULT 'not_required' NOT NULL, 
	consent_version VARCHAR(20), 
	consent_at DATETIME, 
	username VARCHAR(18), 
	id_number VARCHAR(9), 
	first_name VARCHAR(22), 
	middle_name VARCHAR(22), 
	family_name VARCHAR(22), 
	name_extension VARCHAR(10), 
	email_verified BOOLEAN DEFAULT (0) NOT NULL, 
	failed_login_count INTEGER DEFAULT 0 NOT NULL, 
	lockout_tier INTEGER DEFAULT 0 NOT NULL, 
	locked_until DATETIME, 
	last_login_at DATETIME, 
	PRIMARY KEY (id), 
	CONSTRAINT fk_users_barangay_id_barangays FOREIGN KEY(barangay_id) REFERENCES barangays (id) ON DELETE RESTRICT, 
	FOREIGN KEY(role_id) REFERENCES roles (id) ON DELETE RESTRICT
);
INSERT INTO "users" VALUES(1,'maria.santos@example.com','scrypt:32768:8:1$FicHAlkY7wOFTIkQ$f25564810d4e50b1276aa31411e8e72d3df39fdc55e7c60229a72240be95d96f486a5ee26893e1d24260f2aaa3b2a1828b8226bfde2b63abf3744144ddf8edaf',2,1,'2026-11-16 13:29:52.870248','2026-11-16 13:29:55.314510',1,NULL,'not_submitted','privacy-2026-11','2026-11-16 13:29:52.771994','mariasantos','2023-0101','Maria',NULL,'Santos',NULL,1,0,0,NULL,NULL);
INSERT INTO "users" VALUES(2,'alex.rivera@example.com','scrypt:32768:8:1$kTAqA7JVtk4tEUak$166ce475fe1a60e077ac146745e77f28e0c29bc5a2f2366ed1cab9c5ea5b984ecbd7700b66e4dd86021177721b227423ba5fd55ca369f8716bdcd69e1de82305',3,1,'2026-11-16 13:29:53.247211','2026-11-16 13:29:55.314512',1,NULL,'not_submitted','privacy-2026-11','2026-11-16 13:29:52.771994','alexrivera','2023-0102','Alex',NULL,'Rivera',NULL,1,0,0,NULL,NULL);
INSERT INTO "users" VALUES(3,'p9.admin@example.com','scrypt:32768:8:1$j0L1p3Oqh2eTDrtF$827fa7e26ef8e7616c6f7c8a4d5fdb78af7e7cbd6b8cea025940261d307ae61bd89acf10dbc755a1d135df360176d450b22659e0832742e5ee32cdb9c08cc42b',4,1,'2026-11-16 13:29:53.632013','2026-11-16 13:29:55.314513',1,NULL,'not_submitted','privacy-2026-11','2026-11-16 13:29:52.771994','p9admin','2023-0103','Poblacion',NULL,'Admin',NULL,1,0,0,NULL,NULL);
INSERT INTO "users" VALUES(4,'launion.resident@example.com','scrypt:32768:8:1$O5T81XwLy8fchxh7$fb25821fc9b17808d41f703aab6d132a655664e35a7f9db101ebe6165c5bb215b5d213368bcc4befc2590b55eeef15e26299ce760f4dac60fb1a8e5e5e1e37cc',2,1,'2026-11-16 13:29:54.002328','2026-11-16 13:29:54.002332',14,NULL,'not_required','privacy-2026-11','2026-11-16 13:29:52.771994','litomanalo','2023-0104','Lito',NULL,'Manalo',NULL,1,0,0,NULL,NULL);
INSERT INTO "users" VALUES(5,'launion.staff@example.com','scrypt:32768:8:1$w467Um73teKlfUCR$b1d02fcee1d7a024651a5166c4ba2d423f08381568ddceba8510366fb70d538d4951025f802f62e29e56da6cc639113462c621028a610e291c9ca52b62aab2aa',3,1,'2026-11-16 13:29:54.374443','2026-11-16 13:29:54.374447',14,NULL,'not_required','privacy-2026-11','2026-11-16 13:29:52.771994','launionstaff','2023-0105','La Union',NULL,'Staff',NULL,1,0,0,NULL,NULL);
INSERT INTO "users" VALUES(6,'admin@example.com','scrypt:32768:8:1$7raId1W1utCPniDi$acb516dabcd430a87b66d9d18583301cd45a117c563a4595d283fb5ee48bc61c34232f9e3ca7cb6d0d0b87b45f8deb420cae9be969eb2c092b80a42647490a87',1,1,'2026-11-16 13:29:54.869465','2026-11-16 13:29:54.869469',NULL,NULL,'not_required','privacy-2026-11','2026-11-16 13:29:52.771994','platformadmin','2023-0106','Platform',NULL,'Admin',NULL,1,0,0,NULL,NULL);
CREATE INDEX ix_document_requirements_document_type_id ON document_requirements (document_type_id);
CREATE INDEX ix_request_attachments_request_id ON request_attachments (request_id);
CREATE INDEX ix_request_status_history_request_id ON request_status_history (request_id);
CREATE UNIQUE INDEX ix_barangays_slug ON barangays (slug);
CREATE UNIQUE INDEX ix_barangays_psgc_code ON barangays (psgc_code);
CREATE INDEX ix_audit_logs_action ON audit_logs (action);
CREATE INDEX ix_audit_logs_actor_user_id ON audit_logs (actor_user_id);
CREATE INDEX ix_audit_logs_barangay_id ON audit_logs (barangay_id);
CREATE INDEX ix_notifications_user_id ON notifications (user_id);
CREATE INDEX ix_notifications_barangay_id ON notifications (barangay_id);
CREATE INDEX ix_document_type_versions_document_type_id ON document_type_versions (document_type_id);
CREATE INDEX ix_document_requests_document_type_id ON document_requests (document_type_id);
CREATE INDEX ix_document_requests_resident_user_id ON document_requests (resident_user_id);
CREATE INDEX ix_document_requests_barangay_id ON document_requests (barangay_id);
CREATE INDEX ix_requests_resident_status ON document_requests (resident_user_id, status);
CREATE INDEX ix_document_requests_document_type_version_id ON document_requests (document_type_version_id);
CREATE INDEX ix_document_requests_status ON document_requests (status);
CREATE INDEX ix_document_requests_client_token ON document_requests (client_token);
CREATE UNIQUE INDEX ix_document_requests_reference_number ON document_requests (reference_number);
CREATE INDEX ix_requests_barangay_status ON document_requests (barangay_id, status);
CREATE INDEX ix_request_attachments_requirement_key ON request_attachments (requirement_key);
CREATE INDEX ix_document_types_barangay_id ON document_types (barangay_id);
CREATE INDEX ix_document_types_published_version_id ON document_types (published_version_id);
CREATE INDEX ix_identity_verifications_user_id ON identity_verifications (user_id);
CREATE INDEX ix_identity_verifications_barangay_id ON identity_verifications (barangay_id);
CREATE INDEX ix_identity_verifications_status ON identity_verifications (status);
CREATE INDEX ix_identity_verifications_id_number_hmac ON identity_verifications (id_number_hmac);
CREATE INDEX ix_verifications_barangay_status ON identity_verifications (barangay_id, status);
CREATE UNIQUE INDEX ix_users_email ON users (email);
CREATE INDEX ix_users_verification_status ON users (verification_status);
CREATE INDEX ix_users_barangay_id ON users (barangay_id);
CREATE UNIQUE INDEX ix_users_username ON users (username);
CREATE UNIQUE INDEX ix_users_id_number ON users (id_number);
CREATE INDEX ix_auth_questions_user_id ON auth_questions (user_id);
CREATE INDEX ix_otp_codes_user_id ON otp_codes (user_id);
CREATE UNIQUE INDEX ix_otp_codes_challenge ON otp_codes (challenge);
CREATE INDEX ix_otp_user_purpose ON otp_codes (user_id, purpose);
CREATE INDEX ix_password_history_user_id ON password_history (user_id);
CREATE INDEX ix_login_attempts_user_id ON login_attempts (user_id);
CREATE INDEX ix_login_attempts_username_typed ON login_attempts (username_typed);
CREATE INDEX ix_login_attempts_ip_time ON login_attempts (ip_address, created_at);
CREATE INDEX ix_login_attempts_username_time ON login_attempts (username_typed, created_at);
CREATE UNIQUE INDEX ix_ip_blocks_ip_address ON ip_blocks (ip_address);
CREATE INDEX ix_security_sessions_user_id ON security_sessions (user_id);
CREATE INDEX ix_activity_log_event_type ON activity_log (event_type);
CREATE INDEX ix_activity_log_username_typed ON activity_log (username_typed);
CREATE INDEX ix_activity_log_user_id ON activity_log (user_id);
CREATE INDEX ix_activity_log_ip_address ON activity_log (ip_address);
CREATE INDEX ix_activity_log_created_at ON activity_log (created_at);
CREATE INDEX ix_activity_event_time ON activity_log (event_type, created_at);
COMMIT;

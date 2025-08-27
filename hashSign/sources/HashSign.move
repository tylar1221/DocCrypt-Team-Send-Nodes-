module HashSign::doccrypt {
    // Import the necessary libraries/modules
    use std::string::String;  // String handling library
    use std::vector;          // Vector (dynamic array) library
    use aptos_framework::account;  // Account management module from the Aptos framework
    use aptos_framework::event;    // Event handling module from the Aptos framework
    use aptos_framework::timestamp; // Timestamp management module from the Aptos framework
    use aptos_std::simple_map::{Self, SimpleMap};  // Simple map library for key-value storage

    // Define the structure to store document details
    struct Document has store, drop, copy {
        id: u64,                        // Unique identifier for the document
        content_hash: String,       // Hash of the document content
        creator: address,               // Address of the document creator
        signers: vector<address>,       // List of addresses who are signers of the document
        signatures: vector<Signature>,  // List of signatures added to the document
        is_completed: bool,             // Boolean indicating if all signers have signed the document
    }

    // Define the structure to store a signature
    struct Signature has store, drop, copy {
        signer: address,   // Address of the signer
        timestamp: u64,    // Timestamp when the document was signed
    }

    // Define a global store to manage documents
    struct GlobalDocumentStore has key {
        documents: SimpleMap<u64, Document>,  // Map storing documents by their unique ID
        document_counter: u64,  // Counter to assign unique IDs to documents
    }

    // Define a structure to manage events for document creation and signing
    struct EventStore has key {
        create_document_events: event::EventHandle<CreateDocumentEvent>,  // Event handle for document creation events
        sign_document_events: event::EventHandle<SignDocumentEvent>,  // Event handle for document signing events
    }

    // Define the event structure for document creation
    struct CreateDocumentEvent has drop, store {
        document_id: u64,   // Unique ID of the created document
        creator: address,   // Address of the document creator
    }

    // Define the event structure for document signing
    struct SignDocumentEvent has drop, store {
        document_id: u64,  // Unique ID of the signed document
        signer: address,   // Address of the signer
    }

    // Error constants
    const E_DOCUMENT_COMPLETED: u64 = 1;
    const E_UNAUTHORIZED_SIGNER: u64 = 2;
    const E_DOCUMENT_NOT_FOUND: u64 = 3;
    const E_DOCUMENT_INVALID_ID: u64 = 4;

    // Initialize the GlobalDocumentStore and EventStore
    fun init_module(account: &signer) {
        // Create and store the GlobalDocumentStore
        move_to(account, GlobalDocumentStore {
            // Initialize an empty SimpleMap for documents
            documents: simple_map::create(),  
            // Initialize the document counter to 0
            document_counter: 0,  
        });
        // Create and store the EventStore
        move_to(account, EventStore {
            // Create an event handle for document creation events
            create_document_events: account::new_event_handle<CreateDocumentEvent>(account),  
            // Create an event handle for document signing events
            sign_document_events: account::new_event_handle<SignDocumentEvent>(account),  
        });
    }

    // Create a new document
    public entry fun create_document(creator: &signer, content_hash: String, signers: vector<address>) acquires GlobalDocumentStore, EventStore {
        // Get the creator's address
        let creator_address = std::signer::address_of(creator);
        // Borrow a mutable reference to the GlobalDocumentStore
        let store = borrow_global_mut<GlobalDocumentStore>(@HashSign);
        // Borrow a mutable reference to the EventStore
        let event_store = borrow_global_mut<EventStore>(@HashSign);  
        
        // Create a new Document object and initialize its fields
        let document = Document {
            // Assign a unique ID based on the document counter
            id: store.document_counter,  
            // Store the provided content hash
            content_hash,
            // Store the creator's address  
            creator: creator_address,
            // Store the provided list of signers 
            signers,  
            // Initialize an empty vector for signatures
            signatures: vector::empty(),
            // Set the document to false as not completed initially 
            is_completed: false,
        };

        // Add the new document to the documents map
        simple_map::add(&mut store.documents, store.document_counter, document);
        
        // Emit an event to signal the creation of a new document
        event::emit_event(&mut event_store.create_document_events, CreateDocumentEvent {
            document_id: store.document_counter,  // Use the current document counter as the document ID
            creator: creator_address,  // Store the creator's address in the event
        });

        // Increment the document counter for the next document creation
        store.document_counter = store.document_counter + 1;
    }

    // Sign a document
    public entry fun sign_document(signer: &signer, document_id: u64) acquires GlobalDocumentStore, EventStore {
        // Get the signer's address
        let signer_address = std::signer::address_of(signer);
        // Borrow a mutable reference to the GlobalDocumentStore
        let store = borrow_global_mut<GlobalDocumentStore>(@HashSign);
        // Borrow a mutable reference to the EventStore
        let event_store = borrow_global_mut<EventStore>(@HashSign);
        
        // Ensure the document_id is within bounds
        assert!(simple_map::contains_key(&store.documents, &document_id), E_DOCUMENT_NOT_FOUND);

        // Borrow a mutable reference to the document with the specified ID
        let document = simple_map::borrow_mut(&mut store.documents, &document_id);
        // Ensure the document is not yet completed
        assert!(!document.is_completed, E_DOCUMENT_COMPLETED);
        // Ensure the signer is authorized to sign the document
        assert!(vector::contains(&document.signers, &signer_address), E_UNAUTHORIZED_SIGNER);

        // Create a new Signature object and initialize its fields
        let signature = Signature {
            signer: signer_address,  // Store the signer's address
            timestamp: timestamp::now_microseconds(),  // Store the current timestamp in microseconds
        };

        // Add the new signature to the document's signatures vector
        vector::push_back(&mut document.signatures, signature);

        // Emit an event to signal the signing of the document
        event::emit_event(&mut event_store.sign_document_events, SignDocumentEvent {
            document_id,  // Store the document ID in the event
            signer: signer_address,  // Store the signer's address in the event
        });

        // Check if all signers have signed the document
        if (vector::length(&document.signatures) == vector::length(&document.signers)) {
            // If all signers have signed, mark the document as completed
            document.is_completed = true;
        }
    }

    // Get a document by its ID
    #[view]
    public fun get_document(document_id: u64): Document acquires GlobalDocumentStore {
        // Borrow a reference to the GlobalDocumentStore
        let store = borrow_global<GlobalDocumentStore>(@HashSign);
        // Ensure the document exists in the store
        assert!(simple_map::contains_key(&store.documents, &document_id), E_DOCUMENT_INVALID_ID); 
        // Return the document
        *simple_map::borrow(&store.documents, &document_id)
    }

    // Get all documents in the GlobalDocumentStore
    #[view]
    public fun get_all_documents(): vector<Document> acquires GlobalDocumentStore {
        // Borrow a reference to the GlobalDocumentStore
        let store = borrow_global<GlobalDocumentStore>(@HashSign);
        // Initialize an empty vector to store all documents
        let all_documents = vector::empty<Document>();
        let i = 0;
        // Iterate over all possible document IDs
        while (i < store.document_counter) {
            // If the document exists, add it to the all_documents vector
            if (simple_map::contains_key(&store.documents, &i)) {
                vector::push_back(&mut all_documents, *simple_map::borrow(&store.documents, &i));
            };
            i = i + 1;
        };
        // Return the vector containing all documents
        all_documents
    }

    // Get the total number of documents created
    #[view]
    public fun get_total_documents(): u64 acquires GlobalDocumentStore {
        // Borrow a reference to the GlobalDocumentStore
        let store = borrow_global<GlobalDocumentStore>(@HashSign);
        // Return the current document counter, representing the total number of documents
        store.document_counter
    }

    // ========== TESTS ==========
    #[test_only]
    use std::string;

    #[test_only]
    public fun init_for_test(deployer: &signer) {
        init_module(deployer);
    }

    #[test(deployer = @HashSign, creator = @0x123, signer1 = @0x456, signer2 = @0x789)]
    public fun test_create_document_success(deployer: &signer, creator: &signer, signer1: &signer, signer2: &signer) acquires GlobalDocumentStore, EventStore {
        // Initialize the module
        init_for_test(deployer);

        // Create signers vector
        let signers = vector::empty<address>();
        vector::push_back(&mut signers, std::signer::address_of(signer1));
        vector::push_back(&mut signers, std::signer::address_of(signer2));

        // Create document
        create_document(creator, string::utf8(b"document_hash_123"), signers);

        // Verify document was created correctly
        let document = get_document(0);
        assert!(document.id == 0, 0);
        assert!(document.content_hash == string::utf8(b"document_hash_123"), 1);
        assert!(document.creator == std::signer::address_of(creator), 2);
        assert!(!document.is_completed, 3);
        assert!(vector::length(&document.signatures) == 0, 4);
        assert!(vector::length(&document.signers) == 2, 5);

        // Verify total documents count
        assert!(get_total_documents() == 1, 6);
    }

    #[test(deployer = @HashSign, creator = @0x123, signer1 = @0x456)]
    public fun test_create_multiple_documents(deployer: &signer, creator: &signer, signer1: &signer) acquires GlobalDocumentStore, EventStore {
        init_for_test(deployer);

        let signers = vector::empty<address>();
        vector::push_back(&mut signers, std::signer::address_of(signer1));

        // Create first document
        create_document(creator, string::utf8(b"hash_1"), signers);
        
        // Create second document
        create_document(creator, string::utf8(b"hash_2"), signers);

        // Verify both documents exist with correct IDs
        let doc1 = get_document(0);
        let doc2 = get_document(1);
        
        assert!(doc1.id == 0, 0);
        assert!(doc2.id == 1, 1);
        assert!(doc1.content_hash == string::utf8(b"hash_1"), 2);
        assert!(doc2.content_hash == string::utf8(b"hash_2"), 3);
        assert!(get_total_documents() == 2, 4);
    }

    #[test(deployer = @HashSign, creator = @0x123, signer1 = @0x456, signer2 = @0x789)]
    public fun test_sign_document_success(deployer: &signer, creator: &signer, signer1: &signer, signer2: &signer) acquires GlobalDocumentStore, EventStore {
        init_for_test(deployer);

        // Create document with two signers
        let signers = vector::empty<address>();
        vector::push_back(&mut signers, std::signer::address_of(signer1));
        vector::push_back(&mut signers, std::signer::address_of(signer2));
        
        create_document(creator, string::utf8(b"test_hash"), signers);

        // First signer signs
        sign_document(signer1, 0);

        let document = get_document(0);
        assert!(vector::length(&document.signatures) == 1, 0);
        assert!(!document.is_completed, 1); // Not completed yet

        // Second signer signs
        sign_document(signer2, 0);

        let document = get_document(0);
        assert!(vector::length(&document.signatures) == 2, 2);
        assert!(document.is_completed, 3); // Now completed
    }

    #[test(deployer = @HashSign, creator = @0x123, signer1 = @0x456)]
    public fun test_single_signer_completion(deployer: &signer, creator: &signer, signer1: &signer) acquires GlobalDocumentStore, EventStore {
        init_for_test(deployer);

        // Create document with single signer
        let signers = vector::empty<address>();
        vector::push_back(&mut signers, std::signer::address_of(signer1));
        
        create_document(creator, string::utf8(b"single_signer_hash"), signers);

        // Single signer signs
        sign_document(signer1, 0);

        let document = get_document(0);
        assert!(vector::length(&document.signatures) == 1, 0);
        assert!(document.is_completed, 1); // Should be completed immediately
    }

    #[test(deployer = @HashSign, creator = @0x123, unauthorized = @0x999)]
    #[expected_failure(abort_code = 2)] // E_UNAUTHORIZED_SIGNER
    public fun test_sign_document_unauthorized_signer(deployer: &signer, creator: &signer, unauthorized: &signer) acquires GlobalDocumentStore, EventStore {
        init_for_test(deployer);

        let signers = vector::empty<address>();
        vector::push_back(&mut signers, @0x456); // Different address
        
        create_document(creator, string::utf8(b"test_hash"), signers);

        // Unauthorized signer tries to sign
        sign_document(unauthorized, 0);
    }

    #[test(deployer = @HashSign, creator = @0x123, signer1 = @0x456)]
    #[expected_failure(abort_code = 1)] // E_DOCUMENT_COMPLETED
    public fun test_sign_completed_document(deployer: &signer, creator: &signer, signer1: &signer) acquires GlobalDocumentStore, EventStore {
        init_for_test(deployer);

        let signers = vector::empty<address>();
        vector::push_back(&mut signers, std::signer::address_of(signer1));
        
        create_document(creator, string::utf8(b"test_hash"), signers);

        // Sign the document (completes it)
        sign_document(signer1, 0);

        // Try to sign again - should fail
        sign_document(signer1, 0);
    }

    #[test(deployer = @HashSign, creator = @0x123, signer1 = @0x456)]
    #[expected_failure(abort_code = 3)] // E_DOCUMENT_NOT_FOUND
    public fun test_sign_nonexistent_document(deployer: &signer, creator: &signer, signer1: &signer) acquires GlobalDocumentStore, EventStore {
        init_for_test(deployer);

        // Try to sign document that doesn't exist
        sign_document(signer1, 999);
    }

    #[test(deployer = @HashSign)]
    #[expected_failure(abort_code = 4)] // E_DOCUMENT_INVALID_ID
    public fun test_get_nonexistent_document(deployer: &signer) acquires GlobalDocumentStore {
        init_for_test(deployer);

        // Try to get document that doesn't exist
        get_document(999);
    }

    #[test(deployer = @HashSign, creator = @0x123)]
    public fun test_get_all_documents_empty(deployer: &signer, creator: &signer) acquires GlobalDocumentStore {
        init_for_test(deployer);

        let all_docs = get_all_documents();
        assert!(vector::length(&all_docs) == 0, 0);
    }

    #[test(deployer = @HashSign, creator = @0x123, signer1 = @0x456)]
    public fun test_get_all_documents_multiple(deployer: &signer, creator: &signer, signer1: &signer) acquires GlobalDocumentStore, EventStore {
        init_for_test(deployer);

        let signers = vector::empty<address>();
        vector::push_back(&mut signers, std::signer::address_of(signer1));

        // Create multiple documents
        create_document(creator, string::utf8(b"hash_1"), signers);
        create_document(creator, string::utf8(b"hash_2"), signers);
        create_document(creator, string::utf8(b"hash_3"), signers);

        let all_docs = get_all_documents();
        assert!(vector::length(&all_docs) == 3, 0);
        
        // Verify document order and content
        let doc0 = vector::borrow(&all_docs, 0);
        let doc1 = vector::borrow(&all_docs, 1);
        let doc2 = vector::borrow(&all_docs, 2);
        
        assert!(doc0.id == 0, 1);
        assert!(doc1.id == 1, 2);
        assert!(doc2.id == 2, 3);
        assert!(doc0.content_hash == string::utf8(b"hash_1"), 4);
        assert!(doc1.content_hash == string::utf8(b"hash_2"), 5);
        assert!(doc2.content_hash == string::utf8(b"hash_3"), 6);
    }

    #[test(deployer = @HashSign)]
    public fun test_get_total_documents_initial(deployer: &signer) acquires GlobalDocumentStore {
        init_for_test(deployer);

        assert!(get_total_documents() == 0, 0);
    }

    #[test(deployer = @HashSign, creator = @0x123, signer1 = @0x456, signer2 = @0x789)]
    public fun test_signature_timestamps(deployer: &signer, creator: &signer, signer1: &signer, signer2: &signer) acquires GlobalDocumentStore, EventStore {
        init_for_test(deployer);

        let signers = vector::empty<address>();
        vector::push_back(&mut signers, std::signer::address_of(signer1));
        vector::push_back(&mut signers, std::signer::address_of(signer2));
        
        create_document(creator, string::utf8(b"timestamp_test"), signers);

        // Sign with first signer
        sign_document(signer1, 0);
        
        let document = get_document(0);
        let sig1 = vector::borrow(&document.signatures, 0);
        assert!(sig1.signer == std::signer::address_of(signer1), 0);
        assert!(sig1.timestamp > 0, 1); // Should have a timestamp

        // Sign with second signer
        sign_document(signer2, 0);
        
        let document = get_document(0);
        let sig2 = vector::borrow(&document.signatures, 1);
        assert!(sig2.signer == std::signer::address_of(signer2), 2);
        assert!(sig2.timestamp >= sig1.timestamp, 3); // Second signature should be later or equal
    }

    #[test(deployer = @HashSign, creator = @0x123, signer1 = @0x456)]
    public fun test_empty_signers_list(deployer: &signer, creator: &signer, signer1: &signer) acquires GlobalDocumentStore, EventStore {
        init_for_test(deployer);

        let empty_signers = vector::empty<address>();
        
        // Create document with no signers
        create_document(creator, string::utf8(b"no_signers"), empty_signers);

        let document = get_document(0);
        assert!(vector::length(&document.signers) == 0, 0);
        assert!(document.is_completed, 1); // Should be completed immediately since no signers required
    }
}
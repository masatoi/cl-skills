;;;; search.lisp

(defpackage #:cl-skills/src/search
  (:use #:cl)
  (:import-from #:cl-skills/src/registry
                #:list-skills #:skill-id #:skill-revision #:skill-purpose #:skill-keywords)
  (:export #:search-skills))

(in-package #:cl-skills/src/search)

(defun match-count (skill terms)
  (let ((fields (cons (skill-purpose skill) (skill-keywords skill))))
    (count-if (lambda (term)
                (some (lambda (field) (search term field :test #'char-equal)) fields))
              terms)))

(defun ranked-before-p (left right)
  (destructuring-bind (left-score . left-skill) left
    (destructuring-bind (right-score . right-skill) right
      (let ((left-id (skill-id left-skill))
            (right-id (skill-id right-skill)))
        (cond ((/= left-score right-score) (> left-score right-score))
              ((string/= left-id right-id) (string< left-id right-id))
              (t (string< (skill-revision left-skill) (skill-revision right-skill))))))))

(defun search-skills (catalog-directory terms)
  "Find skill revisions by distinct case-insensitive terms in the purpose and keywords."
  (let* ((normalized (mapcar (lambda (term)
                               (string-trim '(#\Space #\Tab #\Newline #\Return) term))
                             terms))
         (words (remove-duplicates (remove "" normalized :test #'string=)
                                   :test #'string-equal)))
    (when words
      (mapcar #'cdr
              (sort (loop for skill in (list-skills catalog-directory)
                          for score = (match-count skill words)
                          when (plusp score) collect (cons score skill))
                    #'ranked-before-p)))))
